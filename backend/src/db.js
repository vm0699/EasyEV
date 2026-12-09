// Simple durable JSON data store.
// Phase 2: swap this module for PostgreSQL (Render Postgres / Supabase) behind the same get()/save() calls.
const fs = require('fs');
const path = require('path');

const DATA_DIR = process.env.DATA_DIR || path.join(__dirname, '..', 'data');
const FILE = path.join(DATA_DIR, 'db.json');
let db = null;
let timer = null;

function load(seed) {
  fs.mkdirSync(DATA_DIR, { recursive: true });
  if (fs.existsSync(FILE)) {
    try { db = JSON.parse(fs.readFileSync(FILE, 'utf8')); } catch (e) { db = null; }
  }
  if (!db || db.version !== seed.VERSION) { db = seed(); saveNow(); }
  return db;
}
function save() { clearTimeout(timer); timer = setTimeout(saveNow, 250); }
function saveNow() {
  const tmp = FILE + '.tmp';
  fs.writeFileSync(tmp, JSON.stringify(db));
  fs.renameSync(tmp, FILE);
}
function reset(seed) { db = seed(); saveNow(); return db; }
function get() { return db; }
let counter = 0;
function id(prefix) {
  counter = (counter + 1) % 1000;
  return prefix + '_' + Date.now().toString(36) + counter.toString(36) + Math.random().toString(36).slice(2, 5);
}
module.exports = { load, save, saveNow, reset, get, id, FILE };
