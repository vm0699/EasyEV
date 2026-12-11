// Auth: phone OTP + JWT (HS256), admin login, SMS provider abstraction.
const crypto = require('crypto');
const DB = require('./db');

const SECRET = process.env.JWT_SECRET || 'easyev-dev-secret-change-me';
const OTP_TTL_MS = 5 * 60 * 1000;
const RESEND_COOLDOWN_MS = 30 * 1000;
const MAX_ATTEMPTS = 5;

const b64 = (o) => Buffer.from(JSON.stringify(o)).toString('base64url');
function sign(payload, ttlSec = 60 * 60 * 24 * 30) {
  const h = b64({ alg: 'HS256', typ: 'JWT' });
  const p = b64({ ...payload, iat: Math.floor(Date.now() / 1000), exp: Math.floor(Date.now() / 1000) + ttlSec });
  const s = crypto.createHmac('sha256', SECRET).update(`${h}.${p}`).digest('base64url');
  return `${h}.${p}.${s}`;
}
function verify(token) {
  try {
    const [h, p, s] = String(token).split('.');
    const exp = crypto.createHmac('sha256', SECRET).update(`${h}.${p}`).digest('base64url');
    if (!s || s.length !== exp.length || !crypto.timingSafeEqual(Buffer.from(s), Buffer.from(exp))) return null;
    const body = JSON.parse(Buffer.from(p, 'base64url').toString());
    if (body.exp < Date.now() / 1000) return null;
    return body;
  } catch (e) { return null; }
}
const hashCode = (phone, code) => crypto.createHash('sha256').update(`${phone}:${code}:${SECRET}`).digest('hex');

// ---- SMS provider abstraction (Phase 1: console). Phase 2: set SMS_PROVIDER=msg91|twilio + keys in env.
async function sendSms(phone, text) {
  const provider = (process.env.SMS_PROVIDER || 'console').toLowerCase();
  if (provider === 'console') { console.log(`[SMS → +91 ${phone}] ${text}`); return { provider, delivered: true }; }
  if (provider === 'msg91') {
    if (!process.env.MSG91_AUTH_KEY || !process.env.MSG91_TEMPLATE_ID) throw new Error('MSG91 not configured');
    // Phase 2: POST https://control.msg91.com/api/v5/otp with authkey + template_id + mobile=91XXXXXXXXXX
    throw new Error('MSG91 integration is enabled in Phase 2');
  }
  if (provider === 'twilio') {
    if (!process.env.TWILIO_SID || !process.env.TWILIO_TOKEN || !process.env.TWILIO_FROM) throw new Error('Twilio not configured');
    throw new Error('Twilio integration is enabled in Phase 2');
  }
  throw new Error('Unknown SMS provider');
}

async function requestOtp(phone) {
  const db = DB.get();
  const last = db.otps.filter((o) => o.phone === phone).sort((a, b) => b.createdAt - a.createdAt)[0];
  if (last && Date.now() - last.createdAt < RESEND_COOLDOWN_MS) {
    const wait = Math.ceil((RESEND_COOLDOWN_MS - (Date.now() - last.createdAt)) / 1000);
    const e = new Error(`Please wait ${wait}s before requesting a new OTP`); e.status = 429; throw e;
  }
  const code = String(crypto.randomInt(100000, 1000000));
  db.otps = db.otps.filter((o) => o.phone !== phone && Date.now() - o.createdAt < OTP_TTL_MS);
  db.otps.push({ phone, hash: hashCode(phone, code), createdAt: Date.now(), expiresAt: Date.now() + OTP_TTL_MS, attempts: 0 });
  DB.save();
  await sendSms(phone, `${code} is your EasyEV verification code. Valid for 5 minutes. Do not share it.`);
  const showDev = (process.env.SHOW_DEV_OTP || 'true') === 'true';
  return { sent: true, expiresInSec: OTP_TTL_MS / 1000, resendInSec: RESEND_COOLDOWN_MS / 1000, devOtp: showDev ? code : undefined };
}
function checkOtp(phone, code) {
  const db = DB.get();
  const rec = db.otps.find((o) => o.phone === phone);
  if (!rec) return { ok: false, error: 'No OTP requested for this number' };
  if (Date.now() > rec.expiresAt) return { ok: false, error: 'OTP expired. Request a new one.' };
  if (rec.attempts >= MAX_ATTEMPTS) return { ok: false, error: 'Too many attempts. Request a new OTP.' };
  rec.attempts++;
  if (rec.hash !== hashCode(phone, String(code).trim())) { DB.save(); return { ok: false, error: `Incorrect OTP (${MAX_ATTEMPTS - rec.attempts} attempts left)` }; }
  db.otps = db.otps.filter((o) => o !== rec); DB.save();
  return { ok: true };
}

function bearer(req) { const h = req.headers.authorization || ''; return h.startsWith('Bearer ') ? h.slice(7) : null; }
function requireUser(req, res, next) {
  const t = verify(bearer(req));
  if (!t || t.role !== 'user') return res.status(401).json({ error: 'Please sign in again' });
  let user = DB.get().users.find((u) => u.id === t.sub);
  // The free cloud server wipes its data on restart. A valid sign-in must survive that,
  // so the account is restored from the signed token instead of logging the driver out.
  if (!user && t.phone) user = DB.get().users.find((u) => u.phone === t.phone);
  if (!user && t.phone) {
    user = { id: t.sub, phone: t.phone, name: t.name || null, email: null, role: 'user', status: 'active', authProvider: 'phone', phoneVerified: true, activeVehicleId: null, wallet: 500, prefs: { cost: 3, time: 3, reliability: 2, battery: 2, green: 1, dailyTargetSoc: 80 }, budget: { daily: 300, weekly: 1200, monthly: 4000, alertPct: 80 }, linkedProviders: ['zapgrid'], helper: { enabled: false, capabilities: [] }, emergencyContacts: [], location: { lat: 13.0067, lng: 80.2206 }, restored: true, createdAt: new Date().toISOString() };
    DB.get().users.push(user); DB.save();
  }
  if (!user) return res.status(401).json({ error: 'Account not found' });
  if (user.status === 'blocked') return res.status(403).json({ error: 'Your account is blocked. Contact support.' });
  req.user = user; next();
}
function requireAdmin(req, res, next) {
  const t = verify(bearer(req));
  if (!t || t.role !== 'admin') return res.status(401).json({ error: 'Admin login required' });
  req.admin = t; next();
}
function adminLogin(username, password) {
  const U = process.env.ADMIN_USER || 'admin', P = process.env.ADMIN_PASSWORD || 'EasyEV@2026';
  const a = Buffer.from(String(username) + ':' + String(password)), b = Buffer.from(U + ':' + P);
  if (a.length !== b.length || !crypto.timingSafeEqual(a, b)) return null;
  return sign({ sub: 'admin', role: 'admin', name: U }, 60 * 60 * 12);
}
module.exports = { sign, verify, requestOtp, checkOtp, requireUser, requireAdmin, adminLogin, sendSms };
