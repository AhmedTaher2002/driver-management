# driver-management — إدارة السواقين

Driver, fleet, trips and money management. Offline-first Flutter app plus an
Angular web demo of the same product.

## Three roles

| Role | Label | What it can do |
| --- | --- | --- |
| Super admin | سوبر أدمن | Creates and manages car owners, sees every account |
| Owner admin | أدمن (صاحب العربية) | Adds his own drivers, manages his own cars, sees his cars only |
| Driver | السواق | Records his own trips, fill-ups and expenses only |

Permissions are a set per role, not a hardcoded page list: the sidebar, the
routes and the data layer all read the same permission map, so a page outside
a role's permissions is neither shown nor reachable by typing its URL.

First run: the app opens a setup screen that creates the super admin account.
Once that account exists the setup screen is gone, and opening its URL lands on
the normal sign-in.

## Layout

- `flutter_app/` — the Flutter app (drift/SQLite, offline first, P2P sync)
- `web_demo/` — the Angular web demo of the same screens (demo data, no server)
- `build/fleet-demo-cloudflare-pages.zip` — static build for Cloudflare Pages
  (direct upload, `base href="/"`, SPA fallback in `_redirects`)

## Web demo

```bash
cd web_demo
npm install
npx ng serve
```

Demo accounts (password `1234`): `admin@fleet.eg` (super admin),
`ahmed@nile-trans.eg` / `mona@delta-dist.eg` (car owners), `0100 1234567`
(driver).

## Flutter app

```bash
cd flutter_app
flutter pub get
dart run build_runner build --delete-conflicting-outputs
flutter run
```

## Notes

- Demo data only: the web demo has no server and no API.
- The web demo keeps the demo session in `localStorage` (demo only).
- Money is stored as integer minor units; the ledger is append-only.
