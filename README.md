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

## Builds (every push to main)

| Platform | Workflow | Latest artifact |
| --- | --- | --- |
| Android (debug APK) | [![Build debug APK](https://github.com/AhmedTaher2002/driver-management/actions/workflows/build-apk.yml/badge.svg)](https://github.com/AhmedTaher2002/driver-management/actions/workflows/build-apk.yml) | [app-debug.apk](https://github.com/AhmedTaher2002/driver-management/releases/download/apk-debug-latest/app-debug.apk) |
| iOS (unsigned IPA) | [![Build unsigned IPA](https://github.com/AhmedTaher2002/driver-management/actions/workflows/build-ipa.yml/badge.svg)](https://github.com/AhmedTaher2002/driver-management/actions/workflows/build-ipa.yml) | [app-unsigned.ipa](https://github.com/AhmedTaher2002/driver-management/releases/download/ipa-unsigned-latest/app-unsigned.ipa) |

Both are testing builds, not store releases. The Android APK is a debug build;
the iOS IPA is unsigned and has to be signed on the way in by Sideloadly with a
free Apple ID, which expires after 7 days (reinstall to renew).

## Parity rule

The Flutter app and the Angular web demo are two faces of one product: same
identity, same three roles (سوبر أدمن / أدمن (صاحب العربية) / السواق), same
permission set. Any feature, screen or fix lands in **both** in the same commit.
If something genuinely cannot exist on one platform, it is written down here
instead of shipping silently on one side.

## Parity checklist

| Area | Flutter | Web demo | Notes |
| --- | --- | --- | --- |
| First-run setup (create super admin, gone afterwards) | yes | yes | Web keeps the account in browser storage; clearing it re-shows setup |
| Shared login, role detected after sign-in | yes | yes | |
| Permission-driven sidebar and URL guards | yes | yes | Web guards routes in the client only, static hosting has no server |
| Dashboard | yes | yes | |
| Owners (add car owner) | yes | yes | Super admin only |
| Vehicles + vehicle detail | yes | yes | |
| Drivers (add driver) | yes | yes | Owner scoped to his own drivers |
| Trips list | yes | yes | |
| Trip detail | yes | not yet | Flutter `/admin/trips/:id` |
| Expenses (+ same-day camera-only photo rule) | yes | yes | Web camera depends on the browser, no camera in the headless demo |
| Accounts / ledger | yes | accounts only | Flutter adds `/admin/ledger-entry` |
| Approvals, settlement, commission, driver statement, vehicle account | yes | not yet | Flutter admin routes |
| Driver statement (day grouping, expense photos, period net with arithmetic, PDF / print) | yes | yes | Flutter: PDF via `pdf`+`printing`; web: `window.print()` |
| Statement drill-down (tap trip / expense / ledger entry for its full detail) | yes | yes | Expense detail shows the photo full size and its approval state |
| «تم الحساب على هذا البند» per line: mark / un-mark, history of who and when, filter (all / settled / open) with running totals | yes | yes | Flutter: Drift tables `StatementSettlements` + `StatementSettlementEvents`, schema v6; web demo keeps the marks in browser storage |
| Monthly car net income report (approved trip revenue − expenses − driver commissions, month selector, arithmetic shown, printable) | yes | yes | Flutter: `/admin/vehicle-income`, opened from the car account card, PDF via `pdf`+`printing`; web: `vehicle-income` page, opened from the car detail page, `window.print()` |
| Toll cards (admin + driver) | yes | driver only | Flutter `/admin/toll-cards` |
| Road entries (`/admin/entries`) | yes | not yet | |
| Reports | yes | yes | |
| Tracking devices | yes | yes | eTrack integration is not claimed to work, no device or emulator |
| Sync center | yes | yes | |
| Backup | yes | not yet | Flutter only |
| Settings | yes | yes | |
| Driver: dashboard, trips, trip detail, entry, expenses, sync, settings | yes | yes | |
