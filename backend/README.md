# fleet-api

The backend for the fleet app: Cloudflare Worker + D1 (SQLite) + R2 for photos.
This is the first slice — schema, auth, and server-side tenant scoping. Nothing is
deployed yet; everything runs locally with `wrangler dev` and a local D1 file.

## Run it locally

```bash
cd backend
npm install
npm run migrate:local   # applies migrations/*.sql to the local D1 database
npm run seed:local      # two owners, three cars, four trips, four expenses
npm run dev             # http://localhost:8787
```

Local state lives in `.wrangler/` (git-ignored). Delete that folder and re-run the
two commands above for a clean database.

Seed logins (password `1234`):

| role | identifier | sees |
| --- | --- | --- |
| super admin | `root@fleet.test` | every tenant |
| owner A (شركة النيل) | `a@nile.test` | own_a cars, drivers, trips, expenses, settlements |
| owner B (مؤسسة الدلتا) | `b@delta.test` | own_b rows |
| driver A | `01000000001` | his own car, trips and ledger |
| driver B | `01000000003` | his own car, trips and ledger |

```bash
TOKEN=$(curl -s -X POST http://localhost:8787/api/auth/login \
  -H 'content-type: application/json' \
  -d '{"identifier":"a@nile.test","password":"1234"}' | jq -r .token)

curl -s http://localhost:8787/api/vehicles -H "authorization: Bearer $TOKEN" | jq
```

## Tests

```bash
npm test   # node --test test/*.test.mjs
```

The suite calls the Worker's `fetch` directly with a real `Request` and a D1
binding backed by SQLite in the test process (`test/helpers/d1.mjs`), with the
real `migrations/*.sql` applied (`test/helpers/migrate.mjs`). No mocks of the
database and no extra test dependency. Ten tests, all about one question: can
account X reach account Y's rows?

## Endpoints

| method | path | who |
| --- | --- | --- |
| GET | `/api/health` | public |
| POST | `/api/auth/login` | public — `{identifier, password}`, email or phone |
| POST | `/api/auth/logout` | signed in |
| GET | `/api/auth/me` | signed in — role comes from the server, never the client |
| GET | `/api/vehicles`, `/api/vehicles/:id` | scoped |
| GET | `/api/drivers`, `/api/drivers/:id`, `/api/drivers/:id/ledger` | scoped |
| GET | `/api/trips`, `/api/trips/:id` | scoped |
| GET | `/api/expenses` | scoped |
| GET | `/api/settlements`, `/api/settlements/:id` | scoped, with the settlement's event log |
| GET | `/api/audit` | owner admin and super admin only |

## Scoping

Every read goes through `src/scope.js`, which turns the signed-in account into a
`WHERE` clause instead of trusting a query parameter:

- `super_admin` — no tenant filter.
- `owner_admin` — `owner_id = account.owner_id`.
- `driver` — `owner_id = account.owner_id AND driver_id = account.driver_id`.

A row outside the scope answers 404, not 403, so an id from another tenant does
not confirm that it exists. A filter naming another tenant's id (`?driverId=...`)
narrows to nothing instead of widening the query.

Auth is email or phone plus a password hashed with PBKDF2-SHA256 (WebCrypto,
per-account salt and iteration count). The bearer token is random, only its
SHA-256 is stored, and logout revokes it.

## Tables (`migrations/0001_init.sql`)

`owners`, `drivers`, `vehicles`, `vehicle_assignments`, `commission_rules`,
`accounts`, `sessions`, `trips`, `trip_stops`, `expenses`, `attachments`,
`driver_financial_accounts`, `financial_transactions`, `statement_settlements`,
`statement_settlement_events`, `audit_logs`.

Every tenant row carries `owner_id`. Money is integer minor units (piasters) and
the ledger is append-only; a commission row is created only on trip approval,
guarded by a partial unique index so a trip cannot be credited twice.

## Next slice

1. Sync: an outbox push (`POST /api/sync/push`) and a changes pull
   (`GET /api/sync/changes?since=`), with the client keeping a local id map so an
   entry made offline keeps its identity when it lands.
2. R2 attachment upload (presigned or through the Worker) for expense photos.
3. Wire the Flutter repositories and the Angular demo to the API.

Acceptance for the sync slice is a two-client test: a trip or expense recorded on
a driver device shows up on the owner's device, and entries made offline upload
when the connection returns.

Deploy (wrangler + D1 create + secrets) waits for the Cloudflare account
credentials.
