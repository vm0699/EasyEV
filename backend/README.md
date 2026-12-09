# EasyEV backend (Phase 1)

Node.js + Express API for the EasyEV Android app, plus the web admin dashboard.
Data is stored in `data/db.json` and seeded with Chennai sample data on the first run.

## Run on the laptop

```
cd backend
npm install
npm start
```

- API: `http://<laptop-ip>:4000/api` (the console prints the LAN URLs)
- Admin dashboard: `http://localhost:4000/admin` (default `admin` / `EasyEV@2026`; change via `.env`)
- Reset sample data: `npm run reset`, or Admin → System → Reset

The phone must be on the same Wi-Fi as the laptop. If Windows asks, allow Node.js through the firewall on **Private networks**.

## Demo data

| What | Value |
|---|---|
| Demo driver | 9876543210 (Arun Kumar, Nexon EV, ₹1,250 wallet) |
| Rescue helper (for a second phone) | 9876500000 (Meena R) |
| OTP | Shown in the app while `SHOW_DEV_OTP=true` |
| Card that succeeds | 4111 1111 1111 1111 |
| Card that is declined | 4000 0000 0000 0002 |
| UPI | demo@okaxis |

Any new 10-digit number creates a new account with a ₹500 welcome credit.

## What is simulated in Phase 1

| Area | Phase 1 | Phase 2 placeholder |
|---|---|---|
| SMS OTP | Console / in-app OTP | `SMS_PROVIDER=msg91` or `twilio` (see `src/auth.js`) |
| Payments | Simulated gateway, GST invoices | Razorpay |
| Charger network | 53 sample stations, static sample status | OCPI / CPO APIs (set `SIMULATE_LIVE_STATUS=true` to fake live changes) |
| Weather | Deterministic Chennai monsoon model | Live weather API |
| Vehicle verification | RC upload + admin review | VAHAN API |
| Assistant | Text intent engine | LLM + voice |
| Rescue Circle | Demo helper accepts, fixed ETA | Live matching, live helper GPS, escrow, KYC |
| C2C Battery Swap (2W/3W) | Declared pack health, swap code, fee | Bluetooth BMS read-out, KYC, deposit escrow, insurance |

## Deploy to Render (free)

1. Push the `EasyEV` folder to a GitHub repository.
2. Render → **New → Blueprint** → pick the repo. `render.yaml` (repo root) creates the `easyev-api` service.
3. Set `ADMIN_PASSWORD` in the Render dashboard.
4. In the app: Profile → Settings → Server → **Render (cloud)**, or build with
   `--dart-define=RENDER_API=https://<your-service>.onrender.com`.

Free Render instances sleep when idle (the first request takes ~30–50 s) and have no persistent disk, so data reseeds after a restart.

## Configuration

See `.env.example` for every setting.
