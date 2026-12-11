// FR22 AI charging assistant — Phase 1: intent engine over live app data.
// Phase 2: route free-form questions to an LLM with these same tools (stations, booking, battery, weather, budget).
const E = require('./engine');
const U = require('./util');

const CITY = /(bengaluru|bangalore|puducherry|pondicherry|pondy|vellore|tirupati|madurai|trichy|tiruchirappalli|mahabalipuram)/i;

function reply(ctx, message) {
  const { db, user, vehicle, lat, lng, stationSummary, budgetInfo } = ctx;
  const m = String(message || '').toLowerCase().trim();
  const here = { lat: lat ?? user.location?.lat ?? 13.0067, lng: lng ?? user.location?.lng ?? 80.2206 };
  const fc = E.forecast(here.lat, here.lng, 12);
  const cards = []; const actions = [];
  const stationCards = (rows) => rows.slice(0, 3).forEach((r) => cards.push({ type: 'station', station: stationSummary(r.station, { ...here, vehicle }), estimate: r.est, reasons: r.reasons, score: r.score }));

  if (!m || /^(hi|hello|hey|vanakkam|help|what can you do)/.test(m)) {
    return { reply: `Hi ${user.name ? user.name.split(' ')[0] : 'there'}! I can find the best charger, book a slot, plan a trip, check weather risk, protect your battery, track your budget or call the EV Rescue Circle. Try "cheapest fast charger near me" or "plan a trip to Puducherry".`, suggestions: ['Cheapest charger near me', 'Is it safe to drive to Velachery tonight?', 'How should I charge to protect my battery?', 'How much have I spent this month?'], cards, actions };
  }
  if (!vehicle) return { reply: 'Add your EV first so I can match connectors and charging speed.', actions: [{ label: 'Add my EV', route: '/vehicle/add' }], cards };

  if (/(stuck|breakdown|broke|dead battery|out of charge|0%|sos|rescue|help me|emergency|puncture|flat)/.test(m)) {
    return { reply: 'Stay safe. Turn on your hazard lights and park away from traffic. I can alert the EV Rescue Circle; nearby helpers and partner tow vans can reach you and take your EV to the nearest charger.', actions: [{ label: 'Open EV Rescue Circle', route: '/rescue' }, { label: 'SOS & share location', route: '/sos' }], cards };
  }
  const tripCity = m.match(CITY);
  if (/trip|route|drive to|going to|travel/.test(m) || tripCity) {
    const name = tripCity ? tripCity[1] : null;
    const map = { bangalore: 'Bengaluru', pondicherry: 'Puducherry', pondy: 'Puducherry', trichy: 'Tiruchirappalli' };
    const place = db.places.find((p) => name && p.name.toLowerCase() === (map[name.toLowerCase()] || name).toLowerCase());
    if (place) {
      const plan = E.planTrip(db.stations, { from: here, to: place, vehicle, startSoc: vehicle.soc || 80 });
      const txt = plan.feasible
        ? `${place.name} is ~${plan.distanceKm} km. With ${vehicle.soc}% you need ${plan.stops.length || 'no'} charging stop${plan.stops.length === 1 ? '' : 's'}${plan.stops.length ? ' (' + plan.stops.map((s) => s.station.area).join(', ') + ')' : ''}, arriving with ~${plan.arriveSoc}%. Total ~${Math.round(plan.totalMin / 60 * 10) / 10} h, charging ₹${Math.round(plan.chargingCost)}.`
        : plan.warning;
      return { reply: txt, actions: [{ label: `Open trip to ${place.name}`, route: '/trip', args: { to: place.name } }], cards };
    }
    return { reply: 'Where do you want to go? I can plan trips to Bengaluru, Puducherry, Vellore, Tirupati, Trichy, Madurai or anywhere in Chennai.', actions: [{ label: 'Open trip planner', route: '/trip' }], cards };
  }
  if (/weather|rain|flood|safe to drive|storm|cyclone|heat|hot/.test(m)) {
    const area = Object.keys(db.floodRisk).find((a) => m.includes(a.toLowerCase().replace('. ', ' ').replace('.', ''))) || Object.keys(db.floodRisk).find((a) => m.includes(a.toLowerCase()));
    const dest = area ? (db.places.find((p) => p.name.startsWith(area)) || db.stations.find((s) => s.area === area)) : here;
    const risk = E.driveRisk({ origin: here, destination: dest, destArea: area || 'your area', floodRisk: db.floodRisk, vehicle });
    return { reply: `${risk.level} risk. ${risk.verdict}${risk.rangeImpactPct ? ` Expect ~${risk.rangeImpactPct}% less range in these conditions.` : ''}`, actions: [{ label: 'Open Weather Risk Forecast', route: '/weather', args: area ? { area } : {} }], cards };
  }
  if (/battery|health|80|degrad|protect|soh|slow charg|fast charg.*bad/.test(m)) {
    const adv = E.batteryAdvice(vehicle, { startSoc: vehicle.soc, targetSoc: 100, tempC: fc[0].tempC, sessionsLast30: db.sessions.filter((s) => s.userId === user.id).slice(-15) });
    return { reply: `For your ${vehicle.model}: charge to ${adv.recommended.targetSoc}% at up to ${adv.recommended.powerKw} kW (~${adv.recommended.minutes} min from ${adv.startSoc}%). Battery wear ₹${adv.recommended.wearCost} vs ₹${adv.requested.wearCost} for a 100% fast charge — about ₹${adv.yearlySaving.toLocaleString('en-IN')} saved a year. Estimated battery health: ${adv.soh}%.`, actions: [{ label: 'Open Battery Care', route: '/battery' }], cards };
  }
  if (/budget|spent|spend|expense|cost this|how much/.test(m)) {
    const b = budgetInfo(user);
    return { reply: `This month you have spent ₹${Math.round(b.spent.month).toLocaleString('en-IN')} of ₹${b.budget.monthly.toLocaleString('en-IN')} (${b.pct.month}%). Projected month end: ₹${Math.round(b.projectedMonth).toLocaleString('en-IN')}. ${b.tips[0] || ''}`, actions: [{ label: 'Open Budget', route: '/budget' }], cards };
  }
  if (/wallet|balance|money|top ?up/.test(m)) {
    return { reply: `Your EasyEV wallet balance is ₹${Math.round(user.wallet).toLocaleString('en-IN')}.`, actions: [{ label: 'Top up wallet', route: '/wallet/topup' }], cards };
  }
  if (/green|solar|renewable|clean/.test(m)) {
    const rows = E.recommend(db.stations.filter((s) => s.renewable), { ...here, vehicle, prefs: { ...user.prefs, green: 6 }, radiusKm: 25, tempC: fc[0].tempC });
    stationCards(rows);
    return { reply: rows.length ? `Here are renewable-powered stations near you. ${rows[0].station.name} runs on ${rows[0].station.renewable.solarPct}% ${rows[0].station.renewable.source.toLowerCase()}.` : 'No renewable stations within range right now.', actions: [{ label: 'See all green stations', route: '/green' }], cards };
  }
  if (/book|reserve|slot/.test(m)) {
    const rows = E.recommend(db.stations, { ...here, vehicle, prefs: user.prefs, tempC: fc[0].tempC });
    stationCards(rows);
    return { reply: rows.length ? `I'd book ${rows[0].station.name}: ${rows[0].reasons[0].toLowerCase()}. Tap a station to pick a slot.` : 'No compatible stations nearby.', actions: rows.length ? [{ label: `Book ${rows[0].station.name}`, route: '/booking/new', args: { stationId: rows[0].station.id } }] : [], cards };
  }
  if (/queue|wait/.test(m)) {
    const rows = E.recommend(db.stations, { ...here, vehicle, prefs: { ...user.prefs, time: 6 }, sortBy: 'time' });
    stationCards(rows);
    return { reply: rows.length ? `${rows[0].station.name} has the shortest wait (${rows[0].wait.label}).` : 'No compatible stations nearby.', cards, actions: [] };
  }
  if (/cheap|low cost|lowest|price|cost|tariff/.test(m)) {
    const rows = E.recommend(db.stations, { ...here, vehicle, prefs: user.prefs, sortBy: 'cost', tempC: fc[0].tempC });
    stationCards(rows);
    return { reply: rows.length ? `Cheapest for ${vehicle.soc}%→80%: ${rows[0].station.name}, about ₹${Math.round(rows[0].est.total)} (${rows[0].distanceKm} km away).` : 'No compatible stations nearby.', actions: [{ label: 'Compare all costs', route: '/compare' }], cards };
  }
  if (/near|closest|fast|charger|charge|station|where/.test(m)) {
    const rows = E.recommend(db.stations, { ...here, vehicle, prefs: user.prefs, sortBy: /near|closest/.test(m) ? 'distance' : undefined, tempC: fc[0].tempC });
    stationCards(rows);
    return { reply: rows.length ? `Best match right now: ${rows[0].station.name} (${rows[0].distanceKm} km, ${rows[0].wait.label}, ₹${Math.round(rows[0].est.total)} to 80%). Why: ${rows[0].reasons.slice(0, 2).join('; ').toLowerCase()}.` : 'No compatible stations nearby.', actions: [{ label: 'Open smart recommendations', route: '/recommend' }], cards };
  }
  return { reply: "I didn't quite get that. I can help with chargers, bookings, trips, weather risk, battery care, budget and rescue.", suggestions: ['Nearest fast charger', 'Plan a trip to Bengaluru', 'Weather risk tonight', 'My budget'], cards, actions };
}
module.exports = { reply };
