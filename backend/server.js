// EasyEV backend — Phase 1
// Run locally:  npm install && npm start   (http://<laptop-ip>:4000, admin at /admin)
// Deploy:       Render blueprint in render.yaml (see README.md)
const path = require('path');
const fs = require('fs');
// minimal .env loader (no dependency)
const envFile = path.join(__dirname, '.env');
if (fs.existsSync(envFile)) fs.readFileSync(envFile, 'utf8').split(/\r?\n/).forEach((l) => { const m = l.match(/^\s*([A-Z0-9_]+)\s*=\s*(.*)\s*$/); if (m && process.env[m[1]] === undefined) process.env[m[1]] = m[2].replace(/\s+#.*$/, '').trim().replace(/^"|"$/g, ''); });

const express = require('express');
const cors = require('cors');
const DB = require('./src/db');
const seed = require('./src/seed');

DB.load(seed);
if (process.argv.includes('--reset-only')) { DB.reset(seed); console.log('Demo data reset:', DB.FILE); process.exit(0); }

const routes = require('./src/routes');
const adminRouter = require('./src/admin');
const simulator = require('./src/simulator');

const app = express();
app.disable('x-powered-by');
app.use(cors());
app.use(express.json({ limit: '6mb' }));
app.use((req, res, next) => { const t = Date.now(); res.on('finish', () => { if (req.path.startsWith('/api') && !req.path.includes('/health')) console.log(`${req.method} ${req.path} ${res.statusCode} ${Date.now() - t}ms`); }); next(); });

app.get('/api/health', (req, res) => res.json({ ok: true, app: 'EasyEV', phase: 1, time: new Date().toISOString(), stations: DB.get().stations.length }));
app.use('/api/admin', adminRouter(routes));
app.use('/api', routes.router);
app.use('/admin', express.static(path.join(__dirname, 'public', 'admin')));
app.get('/', (req, res) => res.redirect('/admin'));
app.use('/api', (req, res) => res.status(404).json({ error: 'Not found' }));
app.use((e, req, res, next) => { console.error(e); res.status(e.status || 500).json({ error: e.type === 'entity.too.large' ? 'Upload too large' : 'Server error' }); });

simulator.start({ notify: routes.notify, progress: routes.progress });

const PORT = Number(process.env.PORT || 4000);
app.listen(PORT, '0.0.0.0', () => {
  const nets = require('os').networkInterfaces();
  const ips = Object.values(nets).flat().filter((n) => n && n.family === 'IPv4' && !n.internal).map((n) => n.address);
  console.log(`\nEasyEV backend running on port ${PORT}`);
  ips.forEach((ip) => console.log(`  API:   http://${ip}:${PORT}/api   ·  Admin: http://${ip}:${PORT}/admin`));
  console.log(`  Data:  ${DB.FILE}\n`);
});
