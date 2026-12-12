// EasyEV intelligence engine (Phase 1: deterministic models on sample data).
// Phase 2 hooks: live OCPI/OCPP feeds, weather API, routing API, ML wait-time model, LLM assistant.
const { haversine, bearing, angleDiff, round, clamp, projectOnSegment } = require('./util');

const PACK_COST_PER_KWH = 8000; // ₹ replacement cost per kWh (sample assumption)
const CYCLE_LIFE = 3000; // full-equivalent cycles to 80% SOH under ideal use
const GST = 0.18;

// ---------- Stations ----------
function reliability(st, openFaults = 0) {
  const r = st.reliability || {};
  const faultyShare = st.chargers.filter((c) => c.status === 'faulty').length / Math.max(st.chargers.length, 1);
  let score = 0.5 * (r.uptime30d || 90) + 0.3 * (r.successRate || 90) + 0.2 * (100 - Math.min((r.faults30d || 0) * 8, 100));
  score -= openFaults * 4 + faultyShare * 20;
  score = Math.round(clamp(score, 0, 100));
  const label = score >= 90 ? 'Excellent' : score >= 75 ? 'Good' : score >= 60 ? 'Fair' : 'Poor';
  return { score, label, uptime30d: r.uptime30d, successRate: r.successRate, faults30d: r.faults30d, openFaults, faultyChargers: st.chargers.filter((c) => c.status === 'faulty').length };
}
function compatibleChargers(st, vehicle) {
  if (!vehicle) return st.chargers;
  return st.chargers.filter((c) => vehicle.connectors.includes(c.connector) && (c.type === 'AC' || (vehicle.maxDcKw || 0) > 0));
}
function waitTime(st, vehicle) {
  const comp = compatibleChargers(st, vehicle);
  const working = comp.filter((c) => c.status !== 'faulty');
  if (!working.length) return { minutes: null, label: 'No compatible charger', free: 0, queue: st.queue };
  const free = working.filter((c) => c.status === 'available').length;
  if (free > st.queue) return { minutes: 0, label: 'No wait', free, queue: st.queue };
  const minutes = Math.ceil(((st.queue - free + 1) * st.avgSessionMin) / working.length * 0.6);
  return { minutes, label: `~${minutes} min wait`, free, queue: st.queue };
}
function offPeak(st, at = new Date()) {
  const h = at.getHours();
  return st.tariff.offPeakDiscountPct > 0 && (h >= 22 || h < 6);
}
function rateFor(st, charger, at) {
  let rate = charger.type === 'DC' ? st.tariff.perKwhDc : st.tariff.perKwhAc;
  if (offPeak(st, at)) rate = rate * (1 - st.tariff.offPeakDiscountPct / 100);
  return round(rate, 2);
}
function effectivePower(charger, vehicle) {
  if (!vehicle) return charger.powerKw;
  return charger.type === 'DC' ? Math.min(charger.powerKw, vehicle.maxDcKw || 0) : Math.min(charger.powerKw, vehicle.maxAcKw || 3.3);
}
function powerAt(soc, eff, type) {
  if (type === 'DC') return eff * (soc < 50 ? 1 : soc < 80 ? 0.82 : 0.4);
  return eff * (soc < 95 ? 1 : 0.6);
}
function chargeMinutes(vehicle, charger, startSoc, targetSoc) {
  const eff = effectivePower(charger, vehicle);
  if (eff <= 0) return null;
  let min = 0;
  for (let s = startSoc; s < targetSoc; s++) min += ((vehicle.batteryKwh * 0.01) / powerAt(s, eff, charger.type)) * 60;
  return Math.round(min);
}

// ---------- Battery lifetime cost (title feature) ----------
function batteryWear(vehicle, powerKw, startSoc, targetSoc, tempC = 30) {
  const cycles = (vehicle.batteryKwh * (targetSoc - startSoc)) / 100 / vehicle.batteryKwh;
  const cRate = powerKw / vehicle.batteryKwh;
  const stress = 1 + 0.6 * Math.max(0, cRate - 0.5) + (targetSoc > 80 ? (0.25 * (targetSoc - 80)) / 20 : 0) + (tempC > 35 ? (0.3 * (tempC - 35)) / 10 : 0);
  const packCost = vehicle.batteryKwh * PACK_COST_PER_KWH;
  const cost = (cycles / CYCLE_LIFE) * packCost * stress;
  return { cost: round(cost), stress: round(stress, 2), cRate: round(cRate, 2), packCost };
}

function estimate(st, charger, vehicle, startSoc, targetSoc, at = new Date(), tempC = 30) {
  startSoc = clamp(Math.round(startSoc), 0, 99); targetSoc = clamp(Math.round(targetSoc), startSoc + 1, 100);
  const energyToBattery = (vehicle.batteryKwh * (targetSoc - startSoc)) / 100;
  const energy = round(energyToBattery / (charger.type === 'DC' ? 0.93 : 0.9), 2);
  const rate = rateFor(st, charger, at);
  const energyCost = round(energy * rate);
  const service = st.tariff.serviceFee || 0;
  const parking = st.tariff.parkingFee || 0;
  const subtotal = round(energyCost + service + parking);
  const gst = round(subtotal * GST);
  const minutes = chargeMinutes(vehicle, charger, startSoc, targetSoc);
  const power = effectivePower(charger, vehicle);
  const wear = batteryWear(vehicle, power, startSoc, targetSoc, tempC);
  return { stationId: st.id, chargerId: charger.id, connector: charger.connector, chargerType: charger.type, powerKw: power, startSoc, targetSoc, energyKwh: energy, ratePerKwh: rate, offPeak: offPeak(st, at), energyCost, serviceFee: service, parkingFee: parking, subtotal, gst, total: round(subtotal + gst), minutes, batteryWearCost: wear.cost, batteryStress: wear.stress, cRate: wear.cRate, rangeAddedKm: Math.round((energyToBattery / vehicle.effKwhPer100) * 100) };
}
function bestCharger(st, vehicle) {
  const comp = compatibleChargers(st, vehicle).filter((c) => c.status !== 'faulty');
  if (!comp.length) return null;
  return comp.sort((a, b) => (a.status === 'available' ? 0 : 1) - (b.status === 'available' ? 0 : 1) || effectivePower(b, vehicle) - effectivePower(a, vehicle))[0];
}

// ---------- FR09 Smart charger selection ----------
function recommend(stations, { lat, lng, vehicle, prefs, radiusKm = 20, openFaultsBy = {}, tempC = 30, limit = 10, sortBy }) {
  const w = { cost: 3, time: 3, reliability: 2, battery: 2, green: 1, ...(prefs || {}) };
  const startSoc = clamp(vehicle.soc || 30, 0, 79); const target = Math.max((prefs && prefs.dailyTargetSoc) || 80, startSoc + 5);
  const rows = [];
  for (const st of stations) {
    if (!st.active) continue;
    const dist = round(haversine({ lat, lng }, st) * 1.3, 1);
    if (dist > radiusKm) continue;
    const ch = bestCharger(st, vehicle); if (!ch) continue;
    const est = estimate(st, ch, vehicle, startSoc, target, new Date(), tempC);
    const wt = waitTime(st, vehicle); const rel = reliability(st, openFaultsBy[st.id] || 0);
    const driveMin = Math.round((dist / 22) * 60);
    rows.push({ station: st, charger: ch, est, wait: wt, rel, distanceKm: dist, driveMin, totalMin: driveMin + (wt.minutes || 0) + (est.minutes || 0), green: st.renewable ? st.renewable.solarPct : 0 });
  }
  if (!rows.length) return [];
  const span = (k) => { const v = rows.map(k); const mn = Math.min(...v), mx = Math.max(...v); return (x) => (mx === mn ? 0 : (x - mn) / (mx - mn)); };
  const nCost = span((r) => r.est.total), nTime = span((r) => r.totalMin), nWear = span((r) => r.est.batteryWearCost), nRel = span((r) => r.rel.score), nGreen = span((r) => r.green);
  const sumW = w.cost + w.time + w.reliability + w.battery + w.green || 1;
  for (const r of rows) {
    const penalty = w.cost * nCost(r.est.total) + w.time * nTime(r.totalMin) + w.reliability * (1 - nRel(r.rel.score)) + w.battery * nWear(r.est.batteryWearCost) + w.green * (1 - nGreen(r.green));
    r.score = Math.round(100 - (penalty / sumW) * 100);
  }
  const minCost = Math.min(...rows.map((r) => r.est.total)), minTime = Math.min(...rows.map((r) => r.totalMin));
  for (const r of rows) {
    const reasons = [];
    if (r.est.total === minCost) reasons.push('Lowest total cost nearby');
    if (r.totalMin === minTime) reasons.push('Fastest overall (drive + wait + charge)');
    if (r.wait.minutes === 0) reasons.push('No waiting right now');
    if (r.rel.score >= 90) reasons.push(`Highly reliable (${r.rel.score}/100)`);
    if (r.green >= 50) reasons.push(`${r.green}% renewable energy`);
    if (r.est.cRate <= 0.7) reasons.push('Battery-friendly charging speed');
    if (r.est.offPeak) reasons.push('Off-peak discount active');
    if (!reasons.length) reasons.push('Balanced on cost, time and reliability');
    r.reasons = reasons;
  }
  const sorters = { cost: (a, b) => a.est.total - b.est.total, time: (a, b) => a.totalMin - b.totalMin, distance: (a, b) => a.distanceKm - b.distanceKm, green: (a, b) => b.green - a.green || a.distanceKm - b.distanceKm };
  rows.sort(sorters[sortBy] || ((a, b) => b.score - a.score));
  return rows.slice(0, limit);
}

// ---------- FR11 / FR12 Battery & climate advice ----------
function batteryAdvice(vehicle, { startSoc, targetSoc, chargerPowerKw, tempC = 30, tripTomorrow = false, sessionsLast30 = [] }) {
  startSoc = clamp(startSoc ?? vehicle.soc ?? 30, 0, 99);
  const recTarget = tripTomorrow ? 95 : 80;
  const maxC = tempC > 38 ? 0.4 : tempC > 35 ? 0.5 : 0.7;
  const recPower = round(Math.min(chargerPowerKw || vehicle.maxDcKw || vehicle.maxAcKw, Math.max(vehicle.batteryKwh * maxC, vehicle.maxAcKw || 3.3)), 1);
  const userTarget = targetSoc || 100;
  const userPower = chargerPowerKw || vehicle.maxDcKw || vehicle.maxAcKw;
  const fake = (p) => ({ type: p > (vehicle.maxAcKw || 3.3) ? 'DC' : 'AC' });
  const recMin = chargeMinutes(vehicle, { ...fake(recPower), powerKw: recPower }, startSoc, recTarget);
  const userMin = chargeMinutes(vehicle, { ...fake(userPower), powerKw: userPower }, startSoc, Math.max(userTarget, startSoc + 1));
  const wearRec = batteryWear(vehicle, recPower, startSoc, recTarget, tempC);
  const wearUser = batteryWear(vehicle, userPower, startSoc, Math.max(userTarget, startSoc + 1), tempC);
  const fastShare = sessionsLast30.length ? sessionsLast30.filter((s) => s.chargerType === 'DC' && s.powerKw / vehicle.batteryKwh > 0.7).length / sessionsLast30.length : 0.3;
  const ageYears = Math.max(0.5, new Date().getFullYear() - (vehicle.purchaseYear || 2024) + 0.5);
  const soh = round(clamp(100 - ageYears * 1.6 - fastShare * 2.5, 70, 100), 1);
  const perSessionSaving = round(Math.max(0, wearUser.cost - wearRec.cost));
  const tips = [
    `Charge to ${recTarget}% for ${tripTomorrow ? 'tomorrow\'s trip (unplug soon after)' : 'daily use'}; keep 100% only right before long trips.`,
    `Prefer ≤ ${recPower} kW for this battery (${vehicle.batteryKwh} kWh) to keep stress low.`,
    tempC > 35 ? `It is ${tempC}°C now. Charge in shade or after 7 PM; heat speeds up ageing.` : 'Temperature is fine for charging now.',
    'Avoid leaving the car below 10% for long periods.',
    fastShare > 0.4 ? `${Math.round(fastShare * 100)}% of your recent sessions were high-power DC. Mix in AC charging at home or work.` : 'Your DC fast-charging share is healthy.',
  ];
  return {
    vehicleId: vehicle.id, startSoc, recommended: { targetSoc: recTarget, powerKw: recPower, minutes: recMin, wearCost: wearRec.cost },
    requested: { targetSoc: userTarget, powerKw: userPower, minutes: userMin, wearCost: wearUser.cost },
    perSessionSaving, yearlySaving: Math.round(perSessionSaving * 150), soh, fastShare: round(fastShare, 2), packCost: wearRec.packCost, tempC, tips,
  };
}

// ---------- Weather (sample forecast generator, Chennai NE-monsoon pattern) ----------
function hash(str) { let h = 2166136261; for (let i = 0; i < str.length; i++) { h ^= str.charCodeAt(i); h = Math.imul(h, 16777619); } return h >>> 0; }
function forecast(lat, lng, hours = 48) {
  const now = new Date(); now.setMinutes(0, 0, 0);
  const daySeed = hash(now.toISOString().slice(0, 10));
  const out = [];
  for (let i = 0; i < hours; i++) {
    const t = new Date(now.getTime() + i * 3600000); const h = t.getHours(); const d = Math.floor(i / 24);
    const ds = (daySeed + d * 7919) % 1000 / 1000;
    let temp = 24.5 + 6.5 * Math.sin(((h - 8) / 24) * 2 * Math.PI) + ds * 1.5 + (lng < 79.5 ? 2.5 : 0);
    // evening convective rain band; heavier on day 0 for demo realism
    const band = h >= 16 && h <= 21 ? 1 : h >= 22 || h <= 2 ? 0.45 : h >= 13 ? 0.3 : 0.08;
    const intensity = d === 0 ? 1.25 : 0.7 + ds * 0.5;
    let rainProb = Math.round(clamp(band * 85 * intensity, 3, 98));
    let rainMm = round(band >= 1 ? 6 + 10 * intensity * (1 - Math.abs(h - 18.5) / 4) : band * 3 * intensity, 1);
    if (rainMm < 0) rainMm = 0;
    if (rainMm > 0) temp -= Math.min(4, rainMm / 3);
    const wind = Math.round(12 + band * 25 * intensity);
    const condition = rainMm >= 15 ? 'Very heavy rain' : rainMm >= 7.5 ? 'Heavy rain' : rainMm >= 2.5 ? 'Moderate rain' : rainMm > 0.5 ? 'Light rain' : temp >= 34 ? 'Hot and sunny' : h >= 6 && h <= 18 ? 'Partly cloudy' : 'Clear night';
    out.push({ time: t.toISOString(), hour: h, tempC: round(temp, 1), feelsLikeC: round(temp + (rainMm > 0 ? 1 : 3.5), 1), rainProb, rainMm, windKph: wind, humidity: Math.round(62 + band * 28), condition });
  }
  return out;
}
function threat(score) { return score >= 80 ? 'Severe' : score >= 55 ? 'High' : score >= 30 ? 'Moderate' : 'Low'; }
function hourRisk(hr, flood) {
  let s = 0; const reasons = [];
  if (hr.rainMm >= 15) { s += 60; reasons.push('very heavy rain'); } else if (hr.rainMm >= 7.5) { s += 42; reasons.push('heavy rain'); } else if (hr.rainMm >= 2.5) { s += 22; reasons.push('moderate rain'); } else if (hr.rainMm > 0.5) { s += 8; }
  if (hr.rainMm >= 5 && flood > 0.5) { s += Math.round(flood * 30); reasons.push('waterlogging likely'); }
  if (hr.windKph >= 40) { s += 15; reasons.push('strong winds'); }
  if (hr.tempC >= 38) { s += 25; reasons.push('extreme heat'); } else if (hr.tempC >= 35) { s += 10; reasons.push('heat'); }
  return { score: clamp(s, 0, 100), level: threat(s), reasons };
}
function rangeImpact(hr) {
  let pct = 0; if (hr.rainMm > 2) pct += 7; if (hr.tempC >= 34) pct += 6; else if (hr.tempC >= 31) pct += 3; if (hr.windKph > 35) pct += 3;
  return pct;
}
function driveRisk({ origin, destination, destArea, floodRisk, departAt, vehicle }) {
  const fc = forecast(destination.lat, destination.lng, 36);
  const flood = floodRisk[destArea] || 0.3;
  const timeline = fc.map((hr) => ({ ...hr, risk: hourRisk(hr, flood), rangeImpactPct: rangeImpact(hr) }));
  const dep = departAt ? new Date(departAt) : new Date();
  const idx = Math.max(0, timeline.findIndex((x) => new Date(x.time) >= new Date(dep.getTime() - 3599000)));
  const distKm = origin ? round(haversine(origin, destination) * 1.3, 1) : null;
  const durH = distKm ? Math.max(1, Math.ceil(distKm / 30)) : 1;
  const window = timeline.slice(idx, idx + durH);
  const worst = window.reduce((m, x) => (x.risk.score > m.risk.score ? x : m), window[0] || timeline[0]);
  // find safe windows (consecutive Low/Moderate hours) in next 24h
  const windows = []; let cur = null;
  timeline.slice(0, 24).forEach((x) => {
    const ok = x.risk.score < 30;
    if (ok && !cur) cur = { from: x.time, to: x.time }; else if (ok && cur) cur.to = x.time; else if (!ok && cur) { windows.push(cur); cur = null; }
  });
  if (cur) windows.push(cur);
  const nextBad = timeline.slice(idx).find((x) => x.risk.score >= 55);
  const fmt = (iso) => new Date(iso).toLocaleTimeString('en-IN', { hour: 'numeric', hour12: true, timeZone: 'Asia/Kolkata' });
  const istDay = (iso) => new Date(iso).toLocaleDateString('en-IN', { timeZone: 'Asia/Kolkata' });
  const today = istDay(new Date().toISOString());
  const winLabel = (a, b) => `${fmt(a)}${istDay(a) !== today ? ' tmrw' : ''} – ${fmt(b)}${istDay(b) !== today ? ' tmrw' : ''}`;
  let verdict, canDrive;
  if (worst.risk.score >= 80) { canDrive = false; verdict = `Avoid driving to ${destArea || 'this destination'} at ${fmt(worst.time)}: ${worst.risk.reasons.join(', ')}.`; }
  else if (worst.risk.score >= 55) { canDrive = false; verdict = `Risky at ${fmt(worst.time)} (${worst.risk.reasons.join(', ')}). Leave earlier or wait it out.`; }
  else if (nextBad) { canDrive = true; verdict = `You can drive now. Plan to be back before ${fmt(nextBad.time)}; ${nextBad.risk.reasons.join(', ')} expected after that.`; }
  else { canDrive = true; verdict = 'Conditions look good for your drive.'; }
  const rangePct = Math.max(...window.map((x) => x.rangeImpactPct), 0);
  const vRange = vehicle ? Math.round(((vehicle.batteryKwh * (vehicle.soc || 50)) / 100 / vehicle.effKwhPer100) * 100) : null;
  return {
    destination: destArea || destination.name, distanceKm: distKm, departAt: dep.toISOString(), canDrive, level: worst.risk.level, score: worst.risk.score, verdict,
    worstHour: worst, safeWindows: windows.map((w) => ({ from: w.from, to: w.to, label: winLabel(w.from, new Date(new Date(w.to).getTime() + 3600000).toISOString()) })),
    rangeImpactPct: rangePct, estimatedRangeKm: vRange != null ? Math.round(vRange * (1 - rangePct / 100)) : null, normalRangeKm: vRange,
    alerts: timeline.filter((x) => x.risk.score >= 55).length ? [{ level: 'Orange', title: 'Heavy rain alert (sample)', body: `Heavy rain and waterlogging possible in low-lying areas between ${fmt(timeline.find((x) => x.risk.score >= 55).time)} and ${fmt(timeline.filter((x) => x.risk.score >= 55).slice(-1)[0].time)}.` }] : [],
    timeline: timeline.slice(0, 24), floodRisk: flood, source: 'EasyEV sample forecast (live weather API in Phase 2)',
  };
}
function climateAdvice(fc) {
  const now = fc[0]; const next12 = fc.slice(0, 12);
  const coolest = next12.reduce((m, x) => (x.tempC < m.tempC ? x : m), next12[0]);
  const rainy = next12.filter((x) => x.rainMm >= 2.5);
  const tips = [];
  if (now.tempC >= 35) tips.push('Battery is warm. Use ≤ 0.5C charging power and pick a covered/shaded station.');
  else tips.push('Temperature is ideal for fast charging right now.');
  if (rainy.length) tips.push(`Rain expected around ${new Date(rainy[0].time).toLocaleTimeString('en-IN', { hour: 'numeric', hour12: true, timeZone: 'Asia/Kolkata' })}. Prefer covered stations; avoid plugging in during lightning.`);
  tips.push(`Coolest charging window in the next 12 h: around ${new Date(coolest.time).toLocaleTimeString('en-IN', { hour: 'numeric', hour12: true, timeZone: 'Asia/Kolkata' })} (${coolest.tempC}°C).`);
  if (now.humidity > 85) tips.push('High humidity: keep the charging port cap closed until you plug in.');
  const maxPowerFactor = now.tempC >= 38 ? 0.4 : now.tempC >= 35 ? 0.5 : 0.7;
  return { now, coolest, maxCRate: maxPowerFactor, preferCovered: now.tempC >= 33 || rainy.length > 0, tips, next12 };
}

// ---------- FR19 Trip planner ----------
function planTrip(stations, { from, to, vehicle, startSoc, reservePct = 12, targetPct = 80, rangePenaltyPct = 0, limitPct = 30 }) {
  const roadFactor = 1.22;
  const total = round(haversine(from, to) * roadFactor, 1);
  const kwhPerKm = (vehicle.effKwhPer100 / 100) * (1 + rangePenaltyPct / 100);
  const kmPerPct = (vehicle.batteryKwh / 100) / kwhPerKm;
  const cands = stations.filter((s) => s.active).map((s) => { const p = projectOnSegment(s, from, to); return { s, along: p.t * total, off: p.distKm }; })
    .filter((c) => c.along > 3 && c.along < total - 1 && c.off < 16 && bestCharger(c.s, vehicle) && bestCharger(c.s, vehicle).type === 'DC')
    .sort((a, b) => a.along - b.along);
  let pos = 0, soc = clamp(startSoc, 1, 100); let excluded = []; const stops = []; let feasible = true; let warn = null; let guard = 0;
  while (guard++ < 20) {
    const reach = (soc - reservePct) * kmPerPct;
    if (pos + reach >= total) break;
    const options = cands.filter((c) => c.along > pos + 1 && c.along <= pos + reach);
    if (!options.length) {
      feasible = false;
      const last = stops.length ? stops[stops.length - 1].station.name : null;
      const acNear = stations.filter((s) => s.active).map((s) => { const p = projectOnSegment(s, from, to); return { s, along: p.t * total, off: p.distKm }; })
        .filter((c) => c.off < 9 && c.along > pos + 1 && c.along <= pos + reach && bestCharger(c.s, vehicle) && bestCharger(c.s, vehicle).type !== 'DC');
      excluded = acNear.slice(0, 3).map((c) => ({ name: c.s.name, atKm: Math.round(c.along), reason: `Only ${bestCharger(c.s, vehicle).connector} ${bestCharger(c.s, vehicle).powerKw} kW AC. Too slow for a highway stop, so it is not used in the plan.` }));
      warn = `No compatible DC fast charger between km ${Math.round(pos)} and km ${Math.round(pos + reach)}${last ? ` (last planned stop: ${last})` : ''}. The trip cannot be completed safely with the chargers on this route. Charge higher before leaving or lower your battery limit.`;
      break;
    }
    const best = options.reduce((m, c) => (c.along - 3 * c.off > m.along - 3 * m.off ? c : m), options[0]);
    const arrive = round(soc - (best.along - pos) / kmPerPct, 0);
    const remaining = total - best.along;
    const need = Math.ceil(remaining / kmPerPct + reservePct + 5);
    // charge a little above the preferred cap if that avoids an extra stop
    const tgt = Math.min(100, Math.max(arrive + 10, need <= targetPct + 12 ? need : targetPct));
    const ch = bestCharger(best.s, vehicle);
    const est = estimate(best.s, ch, vehicle, arrive, tgt);
    stops.push({ station: { id: best.s.id, name: best.s.name, area: best.s.area, lat: best.s.lat, lng: best.s.lng, amenities: best.s.amenities, renewable: best.s.renewable }, chargerId: ch.id, chargerLabel: `${ch.connector} ${ch.powerKw} kW`, atKm: Math.round(best.along), arriveSoc: arrive, departSoc: tgt, chargeMin: est.minutes, cost: est.total, detourKm: round(best.off * 2, 1) });
    pos = best.along; soc = tgt;
  }
  const arriveSoc = Math.round(soc - (total - pos) / kmPerPct);
  // Battery % at a point along the route, simulating the planned charging stops (not the original uncharged battery).
  const socAt = (km) => { let p0 = 0, s0 = clamp(startSoc, 1, 100); for (const st of stops) { if (st.atKm <= km) { p0 = st.atKm; s0 = st.departSoc; } } return Math.round(s0 - (km - p0) / kmPerPct); };
  // Low-battery alert: where on the route the battery first drops to the driver's own limit, and the chargers near that point.
  const limit = clamp(limitPct, 10, 60);
  const alertKm = round((clamp(startSoc, 1, 100) - limit) * kmPerPct, 0);
  const dirs = ['north', 'north-east', 'east', 'south-east', 'south', 'south-west', 'west', 'north-west'];
  const heading = dirs[Math.round(bearing(from, to) / 45) % 8];
  const near = stations.filter((s) => s.active && bestCharger(s, vehicle)).map((s) => { const p = projectOnSegment(s, from, to); const ch = bestCharger(s, vehicle); return { s, ch, along: p.t * total, off: p.distKm }; })
    .filter((c) => c.off < 9 && c.along >= 0 && c.along <= total)
    .map((c) => ({ ...c, gap: c.along - Math.max(alertKm, 0) }))
    .filter((c) => c.gap >= -45 && c.gap <= 30)
    .sort((a, b) => (Math.abs(a.gap) + a.off * 2) - (Math.abs(b.gap) + b.off * 2)).slice(0, 4)
    .sort((a, b) => a.along - b.along)
    .map((c) => ({ station: { id: c.s.id, name: c.s.name, area: c.s.area, lat: c.s.lat, lng: c.s.lng }, chargerLabel: `${c.ch.connector} ${c.ch.powerKw} kW`, atKm: Math.round(c.along), offRouteKm: round(c.off, 1), kmFromLimit: round(c.gap, 0), usable: c.ch.type === 'DC', socThere: socAt(c.along) }));
  const frac = alertKm > 0 && alertKm < total ? alertKm / total : null;
  const alert = {
    limitPct: limit, heading, reaches: alertKm < total, alreadyBelow: alertKm <= 0, atKm: Math.max(alertKm, 0),
    point: frac == null ? null : { lat: from.lat + (to.lat - from.lat) * frac, lng: from.lng + (to.lng - from.lng) * frac },
    stations: alertKm < total ? near : [],
  };
  const driveMin = Math.round((total / 55) * 60);
  const chargeMin = stops.reduce((a, s) => a + (s.chargeMin || 0), 0);
  return {
    from, to, distanceKm: total, startSoc, arriveSoc: feasible ? arriveSoc : null, feasible, warning: warn, stops,
    driveMin, chargeMin, totalMin: driveMin + chargeMin, chargingCost: round(stops.reduce((a, s) => a + s.cost, 0)),
    alert, excluded, lastStop: stops.length ? stops[stops.length - 1].station.name : null, reachedKm: Math.round(pos), energyKwh: round(total * kwhPerKm, 1), co2SavedKg: round(total * 0.12, 1),
    polyline: [from, ...stops.map((s) => ({ lat: s.station.lat, lng: s.station.lng })), to],
    note: 'Straight-segment routing on sample data. Road routing (Mapbox Directions) is added in Phase 2.',
  };
}

// ---------- Novelty: On-Drive Charger Radar ----------
function radar(stations, { lat, lng, heading, vehicle, soc, radiusKm = 6, limitPct = 25 }) {
  const here = { lat, lng };
  const out = [];
  for (const st of stations) {
    if (!st.active) continue;
    const d = haversine(here, st); if (d > radiusKm) continue;
    const b = bearing(here, st); const ahead = heading == null || angleDiff(b, heading) <= 65;
    if (!ahead) continue;
    const ch = bestCharger(st, vehicle); if (!ch) continue;
    const free = compatibleChargers(st, vehicle).filter((c) => c.status === 'available').length;
    out.push({ id: st.id, name: st.name, area: st.area, lat: st.lat, lng: st.lng, distanceKm: round(d, 2), bearing: Math.round(b), free, bestPowerKw: ch.powerKw, connector: ch.connector, rate: rateFor(st, ch), renewable: !!st.renewable, rating: st.rating });
  }
  out.sort((a, b) => a.distanceKm - b.distanceKm);
  const rangeKm = vehicle ? Math.round(((vehicle.batteryKwh * (soc ?? vehicle.soc ?? 50)) / 100 / vehicle.effKwhPer100) * 100) : null;
  let alert = null;
  const firstFree = out.find((s) => s.free > 0);
  if (firstFree) {
    const urgent = (soc ?? 50) <= limitPct;
    alert = { level: urgent ? 'urgent' : 'info', title: `${firstFree.bestPowerKw} kW charger ${firstFree.distanceKm < 1 ? Math.round(firstFree.distanceKm * 1000) + ' m' : firstFree.distanceKm + ' km'} ahead`, body: `${firstFree.name} · ${firstFree.free} free · ₹${firstFree.rate}/kWh${urgent ? ' · Battery low, stop here' : ''}`, stationId: firstFree.id };
  }
  return { stations: out.slice(0, 8), alert, rangeKm };
}
const DEMO_DRIVE = [
  [13.0067, 80.2206], [13.0040, 80.2290], [12.9985, 80.2400], [12.9900, 80.2470], [12.9810, 80.2500], [12.9700, 80.2470], [12.9620, 80.2450],
  [12.9520, 80.2420], [12.9420, 80.2390], [12.9300, 80.2350], [12.9180, 80.2310], [12.9050, 80.2285], [12.8920, 80.2270], [12.8780, 80.2250],
  [12.8600, 80.2230], [12.8420, 80.2210], [12.8255, 80.2185],
].map(([lat, lng]) => ({ lat, lng }));

module.exports = { reliability, compatibleChargers, waitTime, rateFor, effectivePower, chargeMinutes, estimate, bestCharger, recommend, batteryWear, batteryAdvice, forecast, driveRisk, climateAdvice, planTrip, radar, DEMO_DRIVE, powerAt, offPeak, GST };
