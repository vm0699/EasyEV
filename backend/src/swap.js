// C2C Battery Swap Circle (Phase 1 basic) — removable-battery 2-wheelers / 3-wheelers only.
// Model: "swap & swap back". The borrower takes the lender's charged pack and leaves their own
// (same-model) depleted pack as collateral. The lender charges it; they swap back within 24 h.
// Car packs are NOT swappable (300–600 kg, high voltage, OEM-locked) — cars are towed to the nearest charger via the Rescue Circle.
//
// Phase 1: declared charge % and health, handover code, fee from wallet, simulated lenders accept.
// Phase 2: Bluetooth BMS read-out of real SOH/charge, KYC, deposit escrow, insurance, damage claims,
//          battery-ID pairing checks, swap-station partner network, live location.
const DB = require('./db');
const U = require('./util');

module.exports = function mountSwap(r, { pay, invoice, notify, err, wrap }) {
  const db = () => DB.get();
  const modelOf = (id) => db().swapModels.find((m) => m.id === id);
  const packView = (p, at) => ({ ...p, modelName: modelOf(p.model)?.name, packKwh: modelOf(p.model)?.packKwh, distanceKm: at ? U.round(U.haversine(at, p), 1) : null });
  const reqView = (q) => {
    const p = db().swapPacks.find((x) => x.id === q.packId);
    const me = db().users.find((u) => u.id === q.userId);
    return { ...q, pack: p ? packView(p) : null, requesterName: me?.name, modelName: modelOf(q.model)?.name };
  };
  const loc = (req) => ({ lat: Number(req.query.lat ?? req.body?.lat ?? req.user.location?.lat ?? 13.0067), lng: Number(req.query.lng ?? req.body?.lng ?? req.user.location?.lng ?? 80.2206) });

  r.get('/swap/models', (req, res) => res.json({ models: db().swapModels }));

  r.get('/swap/packs', (req, res) => {
    const at = loc(req); const model = req.query.model;
    const packs = db().swapPacks
      .filter((p) => p.available && p.ownerId !== req.user.id && (!model || p.model === model))
      .map((p) => packView(p, at)).filter((p) => p.distanceKm <= 20).sort((a, b) => a.distanceKm - b.distanceKm);
    res.json({ packs });
  });

  r.post('/swap/packs', wrap((req, res) => {
    const b = req.body; const m = modelOf(b.model); if (!m) throw err('Choose your battery model');
    const charge = Math.round(Number(b.chargePct)); const soh = Math.round(Number(b.sohPct));
    if (!(charge >= 50 && charge <= 100)) throw err('Only list a pack charged to at least 50%');
    if (!(soh >= 60 && soh <= 100)) throw err('Battery health must be between 60% and 100%');
    const fee = Math.round(Number(b.fee) || 49); if (fee < 20 || fee > 200) throw err('Swap fee must be ₹20–₹200');
    const at = loc(req);
    const p = { id: DB.id('sp'), ownerId: req.user.id, ownerName: req.user.name, model: m.id, chargePct: charge, sohPct: soh, fee, area: String(b.area || 'Near me').slice(0, 40), notes: String(b.notes || '').slice(0, 200), lat: at.lat, lng: at.lng, available: true, rating: 5, swaps: 0, sim: false, createdAt: U.nowIso() };
    db().swapPacks.unshift(p); DB.save(); res.json({ pack: packView(p) });
  }));

  r.put('/swap/packs/:id', wrap((req, res) => {
    const p = db().swapPacks.find((x) => x.id === req.params.id && x.ownerId === req.user.id); if (!p) throw err('Listing not found', 404);
    if (req.body.available !== undefined) p.available = !!req.body.available;
    if (req.body.chargePct !== undefined) p.chargePct = U.clamp(Math.round(req.body.chargePct), 0, 100);
    DB.save(); res.json({ pack: packView(p) });
  }));

  r.get('/swap/mine', (req, res) => {
    const u = req.user;
    const listings = db().swapPacks.filter((p) => p.ownerId === u.id).map((p) => packView(p));
    const requests = db().swapRequests.filter((q) => q.userId === u.id).map(reqView);
    const incoming = db().swapRequests.filter((q) => listings.some((l) => l.id === q.packId)).map(reqView);
    res.json({ listings, requests, incoming });
  });

  r.post('/swap/requests', wrap((req, res) => {
    const u = req.user; const p = db().swapPacks.find((x) => x.id === req.body.packId);
    if (!p || !p.available) throw err('This pack is no longer available', 409);
    if (p.ownerId === u.id) throw err('You cannot swap with yourself');
    if (req.body.model !== p.model) throw err('Packs must be the same model to swap');
    if (db().swapRequests.some((q) => q.userId === u.id && ['requested', 'accepted', 'swapped'].includes(q.status))) throw err('Finish your current swap first');
    const myPct = U.clamp(Math.round(Number(req.body.myPackPct) || 10), 0, 100);
    const q = { id: DB.id('sw'), userId: u.id, packId: p.id, model: p.model, myPackPct: myPct, fee: p.fee, code: String(1000 + Math.floor(Math.random() * 9000)), status: 'requested', createdAt: U.nowIso(), timeline: [{ at: U.nowIso(), status: 'requested', text: `Swap requested with ${p.ownerName}` }] };
    p.available = false;
    db().swapRequests.unshift(q);
    if (!p.sim) notify(p.ownerId, 'swap', 'Battery swap request', `${u.name} wants your charged ${modelOf(p.model)?.name} pack`, { swapId: q.id });
    DB.save(); res.json({ request: reqView(q) });
  }));

  r.get('/swap/requests/:id', wrap((req, res) => {
    const q = db().swapRequests.find((x) => x.id === req.params.id); if (!q) throw err('Swap not found', 404);
    const p = db().swapPacks.find((x) => x.id === q.packId);
    if (q.userId !== req.user.id && p?.ownerId !== req.user.id) throw err('Swap not found', 404);
    res.json({ request: reqView(q), isOwner: p?.ownerId === req.user.id });
  }));

  const ownerAction = (status, text) => wrap((req, res) => {
    const q = db().swapRequests.find((x) => x.id === req.params.id); if (!q) throw err('Swap not found', 404);
    const p = db().swapPacks.find((x) => x.id === q.packId); if (p?.ownerId !== req.user.id) throw err('Only the pack owner can do this', 403);
    if (q.status !== 'requested') throw err('Request already handled');
    q.status = status; q.timeline.push({ at: U.nowIso(), status, text });
    if (status === 'declined') p.available = true;
    notify(q.userId, 'swap', status === 'accepted' ? 'Swap accepted' : 'Swap declined', status === 'accepted' ? `${p.ownerName} accepted. Meet and show code ${q.code}.` : `${p.ownerName} cannot swap right now.`, { swapId: q.id });
    DB.save(); res.json({ request: reqView(q) });
  });
  r.post('/swap/requests/:id/accept', ownerAction('accepted', 'Owner accepted · meet at the pickup point'));
  r.post('/swap/requests/:id/decline', ownerAction('declined', 'Owner declined'));

  // Requester confirms the packs were exchanged and pays the fee.
  r.post('/swap/requests/:id/swapped', wrap((req, res) => {
    const u = req.user; const q = db().swapRequests.find((x) => x.id === req.params.id && x.userId === u.id); if (!q) throw err('Swap not found', 404);
    if (q.status !== 'accepted') throw err('The owner has not accepted yet');
    const p = db().swapPacks.find((x) => x.id === q.packId);
    const pm = pay(u, q.fee, req.body.payMethod, 'swap', q.id, { ...req.body, note: `Battery swap with ${p.ownerName}` });
    const inv = invoice(u, 'swap', q.id, null, [{ label: `C2C battery swap · ${modelOf(q.model)?.name}`, amount: U.round(q.fee / 1.18) }], q.fee, pm);
    q.status = 'swapped'; q.invoiceId = inv.id; q.swappedAt = U.nowIso(); q.returnBy = new Date(Date.now() + 24 * 3600e3).toISOString();
    q.timeline.push({ at: U.nowIso(), status: 'swapped', text: `Packs exchanged · swap back by ${new Date(q.returnBy).toLocaleString('en-IN', { timeZone: 'Asia/Kolkata', dateStyle: 'medium', timeStyle: 'short' })}` });
    if (!p.sim) notify(p.ownerId, 'swap', 'Packs exchanged', `${u.name} has your pack. Charge theirs and swap back within 24 h.`, { swapId: q.id });
    DB.save(); res.json({ request: reqView(q), invoice: inv, payment: pm });
  }));

  r.post('/swap/requests/:id/return', wrap((req, res) => {
    const u = req.user; const q = db().swapRequests.find((x) => x.id === req.params.id && x.userId === u.id); if (!q) throw err('Swap not found', 404);
    if (q.status !== 'swapped') throw err('Nothing to return');
    const p = db().swapPacks.find((x) => x.id === q.packId);
    q.status = 'completed'; q.completedAt = U.nowIso(); q.rating = U.clamp(Number(req.body.rating) || 5, 1, 5);
    q.timeline.push({ at: U.nowIso(), status: 'completed', text: 'Swapped back · both owners have their own packs' });
    if (p) { p.available = true; p.swaps += 1; p.rating = U.round((p.rating * 4 + q.rating) / 5, 1); }
    DB.save(); res.json({ request: reqView(q) });
  }));

  r.post('/swap/requests/:id/cancel', wrap((req, res) => {
    const q = db().swapRequests.find((x) => x.id === req.params.id && x.userId === req.user.id); if (!q) throw err('Swap not found', 404);
    if (!['requested', 'accepted'].includes(q.status)) throw err('This swap can no longer be cancelled');
    q.status = 'cancelled'; q.timeline.push({ at: U.nowIso(), status: 'cancelled', text: 'Cancelled by you' });
    const p = db().swapPacks.find((x) => x.id === q.packId); if (p) p.available = true;
    DB.save(); res.json({ request: reqView(q) });
  }));
};
