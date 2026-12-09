// Live-world simulator for Phase 1: charger status changes, queues, booking reminders/no-shows,
// charging completion notifications, demo rescue/swap acceptance.
// Phase 2: replaced by OCPI/OCPP webhooks and real helper GPS.
const DB = require('./db');
const U = require('./util');

function start({ notify, progress }) {
  const db = () => DB.get();
  // Network tick: every 20s
  setInterval(() => {
    try {
      const d = db(); const r = Math.random;
      const busy = new Set(d.sessions.filter((s) => s.status === 'charging').map((s) => s.chargerId));
      const reservedSoon = new Set(d.bookings.filter((b) => b.status === 'confirmed' && Math.abs(new Date(b.startAt).getTime() - Date.now()) < 30 * 60000).map((b) => b.chargerId));
      const all = d.stations.flatMap((s) => s.chargers.map((c) => ({ s, c })));
      // Random live status changes stand in for operator feeds. Off by default in Phase 1 (live data = Phase 2).
      for (let i = 0; i < (process.env.SIMULATE_LIVE_STATUS === 'true' ? 6 : 0); i++) {
        const { s, c } = all[Math.floor(r() * all.length)];
        if (busy.has(c.id) || c.statusSource === 'user' || c.statusSource === 'admin') continue;
        if (reservedSoon.has(c.id)) { c.status = 'reserved'; continue; }
        const x = r();
        if (c.status === 'faulty') { if (x < 0.15) c.status = 'available'; continue; }
        c.status = x < 0.5 ? 'available' : x < 0.85 ? 'occupied' : x < 0.97 ? 'reserved' : 'faulty';
        if (!s.chargers.some((y) => y.status === 'available') && r() < 0.5) s.chargers[0].status = s.chargers[0].status === 'faulty' ? 'faulty' : 'available';
      }
      if (process.env.SIMULATE_LIVE_STATUS === 'true') d.stations.forEach((s) => { if (r() < 0.15) s.queue = U.clamp(s.queue + (r() < 0.5 ? -1 : 1), 0, 5); });
      // queue → ready
      d.queue.filter((q) => q.status === 'waiting').forEach((q) => {
        const s = d.stations.find((x) => x.id === q.stationId);
        const first = d.queue.filter((x) => x.stationId === q.stationId && x.status === 'waiting')[0] === q;
        const waitedMin = (Date.now() - new Date(q.joinedAt).getTime()) / 60000;
        if (first && (s.chargers.some((c) => c.connector === q.connector && c.status === 'available') && waitedMin > 0.5 || waitedMin > 2.5)) {
          const c = s.chargers.find((c2) => c2.connector === q.connector && c2.status !== 'faulty');
          if (c) { c.status = 'reserved'; c.statusSource = 'operator'; }
          q.status = 'ready'; q.readyAt = U.nowIso(); q.heldChargerId = c?.id;
          notify(q.userId, 'queue', 'Your charger is free', `${s.name} · ${c ? c.label + ' (' + c.connector + ')' : 'charger'} is held for you for 10 minutes.`, { stationId: s.id });
        }
      });
      d.queue.filter((q) => q.status === 'ready' && Date.now() - new Date(q.readyAt).getTime() > 10 * 60000).forEach((q) => (q.status = 'expired'));
      // bookings: reminders and no-shows
      d.bookings.filter((b) => b.status === 'confirmed').forEach((b) => {
        const mins = (new Date(b.startAt).getTime() - Date.now()) / 60000;
        if (mins < 30 && mins > 0 && !b.reminded) { b.reminded = true; const s = d.stations.find((x) => x.id === b.stationId); notify(b.userId, 'booking', 'Booking starts soon', `${s?.name} in ${Math.round(mins)} min · code ${b.code}`, { bookingId: b.id }); }
        if (mins < -20) { b.status = 'no_show'; b.history.push({ at: U.nowIso(), action: 'no_show' }); notify(b.userId, 'booking', 'Booking expired', `You did not arrive within 20 minutes. Reservation fee is non-refundable.`, { bookingId: b.id }); }
      });
      DB.save();
    } catch (e) { console.error('sim tick', e); }
  }, 20000);

  // Fast tick: every 3s — sessions + rescue
  setInterval(() => {
    try {
      const d = db(); let dirty = false;
      d.sessions.filter((s) => s.status === 'charging' && !s.notifiedDone).forEach((s) => {
        const p = progress(s);
        if (p.done) { s.notifiedDone = true; dirty = true; notify(s.userId, 'charging', 'Charging complete', `Reached ${s.targetSoc}%. Unplug within 10 min to avoid idle fees, then stop the session to pay.`); }
      });
      d.rescue.filter((x) => ['searching', 'accepted'].includes(x.status)).forEach((rq) => {
        const age = (Date.now() - new Date(rq.createdAt).getTime()) / 1000;
        if (rq.status === 'searching' && age > 7) {
          const needs = { low_battery: ['v2v', 'portable', 'van'], flat_tyre: ['tyre', 'van'], breakdown: ['tow', 'van'], accident: ['tow', 'van'] }[rq.type] || ['van'];
          const pool = d.users.filter((u) => u.helper?.enabled && u.helper.sim && u.id !== rq.userId && u.helper.capabilities.some((c) => needs.includes(c)));
          const pref = rq.preferredHelperId ? pool.find((u) => u.id === rq.preferredHelperId) : null;
          const h = pref || pool.sort((a, b) => U.haversine(rq, a.helper) - U.haversine(rq, b.helper))[0];
          if (h) {
            // Phase 1: fixed demo ETA, no live helper location (live matching + GPS tracking = Phase 2)
            rq.status = 'accepted'; rq.helperId = h.id; rq.fee = h.helper.fee || 199; rq.etaMin = Math.max(5, Math.round(U.haversine(rq, h.helper) / 25 * 60)); rq.acceptedAt = Date.now();
            rq.timeline.push({ at: U.nowIso(), status: 'accepted', text: `${h.name} accepted and is on the way` });
            notify(rq.userId, 'rescue', 'Helper on the way', `${h.name} (${h.helper.vehicle}) · ETA ${rq.etaMin} min`, { rescueId: rq.id }); dirty = true;
          }
        } else if (rq.status === 'accepted') {
          const h = d.users.find((u) => u.id === rq.helperId); if (!h || !h.helper.sim) return;
          // demo: a simulated helper "arrives" 45 s after accepting
          if (Date.now() - (rq.acceptedAt || 0) > 45000) {
            rq.status = 'arrived'; rq.etaMin = 0; rq.timeline.push({ at: U.nowIso(), status: 'arrived', text: `${h.name} has arrived` });
            notify(rq.userId, 'rescue', 'Helper has arrived', `${h.name} is at your location.`, { rescueId: rq.id }); dirty = true;
          }
        }
      });
      // C2C swap: simulated pack owners accept a request after ~6 s
      (d.swapRequests || []).filter((q) => q.status === 'requested').forEach((q) => {
        const p = d.swapPacks.find((x) => x.id === q.packId);
        if (p?.sim && Date.now() - new Date(q.createdAt).getTime() > 6000) {
          q.status = 'accepted'; q.timeline.push({ at: U.nowIso(), status: 'accepted', text: `${p.ownerName} accepted · meet at ${p.area}` });
          notify(q.userId, 'swap', 'Swap accepted', `${p.ownerName} accepted. Meet at ${p.area} and show code ${q.code}.`, { swapId: q.id }); dirty = true;
        }
      });
      if (dirty) DB.save();
    } catch (e) { console.error('fast tick', e); }
  }, 3000);
}
module.exports = { start };
