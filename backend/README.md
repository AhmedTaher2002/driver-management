# fleet-api

The backend for the fleet app: Cloudflare Worker + D1 (SQLite) + R2 for photos.

The phone is the primary store. Every screen reads and writes the phone's own
SQLite database and works with no connection at all; this server is the replica
that lets the owner see what the driver recorded. Nothing here is on the path of
opening a screen or saving an entry.

Two slices so far: schema, auth and server-side tenant scoping; then sync (push an
outbox, pull a change feed). Nothing is deployed yet; everything runs locally with
`wrangler dev` and a local D1 file.

## Deploy on Cloudflare (Workers Builds)

The Worker is this folder. When the repository is connected to a Worker with
Workers Builds, the build has to run inside `backend/`, not at the repo root, and
the deploy command has to point at the Wrangler config here:

| Setting (Worker -> Settings -> Build) | Value |
| --- | --- |
| Root directory | `backend` |
| Deploy command | `npx wrangler deploy` |
| Build command | `npx wrangler d1 migrations apply fleet-db --remote` |
| Production branch | `main` |

Before the first deploy, on the account:

1. Create the D1 database `fleet-db`, then copy its id into `database_id` in
   `wrangler.toml` (the placeholder id binds to nothing and the Worker answers
   500 on every database call).
2. Create the R2 bucket `fleet-attachments`.

The build command applies `migrations/*.sql` to the deployed database on every
build; Wrangler tracks which migrations already ran, so repeats are no-ops. It
needs an API token with D1: Edit. If the build token only covers Workers, leave
the build command empty and run it once from this folder:

```bash
npx wrangler d1 migrations apply fleet-db --remote
```

### First run on a fresh deployment

A new database has no accounts, so there is nobody to sign in as. Setup runs
exactly once:

The owner creates his own account, by hand, on his own phone:

```
https://<worker-host>/setup?token=<the SETUP_TOKEN secret>
```

That is a real page served by the Worker (Arabic, RTL, mobile-first): name, phone
number, password, confirm password, with the errors shown next to each field. It
creates the first super admin and then shows a success page. A missing or wrong
token, or a deployment that is already set up, answers the same plain «الصفحة مش
متاحة» page with no hints.

`migrations/0005_setup_state.sql` adds the `setup_state` marker: the row is
written on the first successful creation, and while it exists the page and
`/api/setup` both refuse, even if the accounts table is emptied later. There is
no delete path in the API; reopening setup takes a deliberate D1 wipe.

The same thing from a script:

```bash
# 1. a one-time secret, set on the Worker (never in the repository)
npx wrangler secret put SETUP_TOKEN

# 2. create the super admin, using the same name, email or phone and password
#    the app's first-run screen asks for
curl -X POST https://<worker-host>/api/setup \
  -H 'content-type: application/json' \
  -H 'x-setup-token: <the secret you just set>' \
  -d '{"name":"...","identifier":"...","password":"..."}'

# 3. once it answers 201, remove the secret so both doors are closed for good
npx wrangler secret delete SETUP_TOKEN
```

Setup refuses to run when the accounts table already has a row, so a second call
answers 409 and creates nothing. With the super admin signed in, the rest of the
deployment is provisioned through the API, one real record at a time:
`POST /api/owners`, `POST /api/drivers`, `POST /api/vehicles`, and
`POST /api/accounts` for the owner's and the driver's login. No demo accounts, no
default password.

### A forgotten password

Nobody can read a password back, so a person who forgets his sets a new one on
the same kind of page he set the first one on. The link is made here, out of
band, and sent to him:

```bash
CLOUDFLARE_API_TOKEN=... node scripts/make-reset-link.mjs --minutes 60
```

It prints the URL once (`https://<worker-host>/reset?token=...`) and stores only
the SHA-256 of the token in `password_resets`, so a copy of the database cannot
open the page. The page asks for two fields, «الباسورد الجديد» and «تأكيد
الباسورد», with the errors shown next to the field, and then says he can sign in.

What the link can do is deliberately narrow: it sets that one account's password
and nothing else, so the name, the phone login and the role stay exactly as they
were, and no form field can point it at another account or create one. It expires
on its own (`--minutes`, 60 by default, or the `RESET_TTL_MINUTES` variable), the
first successful submit writes `used_at` and closes it for good, and a successful
submit retires any other open link for that account. A missing, expired, already
used or unknown token answers the same plain «الصفحة مش متاحة» page as setup.

**Never seed a deployed database.** `npm run seed:remote` writes the five demo
logins (password `1234`) and synthetic owners, drivers, cars, trips and expenses
into whatever database it points at. Those accounts must never exist on a
deployment anyone can reach. Demo accounts and the synthetic trip/photo checks
belong to a local database or to a throwaway environment that is destroyed
afterwards. Migration `0003_disable_demo_logins.sql` disables those five accounts
and revokes their sessions if a database was ever seeded by mistake.

## What the server keeps, and for how long

As of this commit the server keeps a full copy. It is not a relay that forgets
once the owner has the data:

- **Trips and expenses** stay in D1 indefinitely. A delete on the phone is a
  tombstone (`deleted_at`); the row itself is never removed.
- **Photos** stay in R2 indefinitely. There is no delete path in the API and no
  R2 lifecycle rule, so the object and its `attachments` row outlive the trip
  they belong to.
- **The change feed** (`sync_changes`) is append-only and never trimmed, so the
  server also keeps a history of every change it ever accepted.
- **Sessions** expire after `SESSION_TTL_HOURS` (30 days) and can be revoked.

The one piece that is configurable today is photo retention: set the number of
days in `PHOTO_RETENTION_DAYS` in `wrangler.toml` and apply the matching rule to
the bucket with `npm run photos:retention <days>` (needs R2: Edit). R2 then
deletes the objects; the `attachments` row stays behind, so a URL that outlives
the object answers 404 rather than leaking anything.

Nothing is purged after the owner's phone has pulled a row. Making the server
match "the phone is where the data lives" needs one of:

1. an R2 lifecycle rule, so photo objects disappear N days after upload;
2. an acknowledgement-based purge - each device stores its pull cursor, and a
   scheduled job removes a row once every device in that tenant has pulled past
   it;
3. a plain retention window - rows older than N days are purged, tombstones
   included.

None of the three is built yet.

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
database and no extra test dependency.

Twenty-two tests. Ten are about one question: can account X reach account Y's
rows? Twelve are the sync proof, run as two real clients against one server
(`test/helpers/client.mjs`): each client keeps its own SQLite database, its own
outbox and its own cursor, and talks to the Worker over requests. A trip recorded
on the driver client while `online = false` stays in its outbox, the owner client
does not see it, and once the driver comes back online the same trip appears on
the owner client under the same server id the driver's row now carries.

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
| POST | `/api/attachments?entityType=&entityId=&filename=&mimeType=` | signed in — the photo bytes as the body |
| GET | `/api/attachments/<id>/content` | signed in and in scope — the photo back |
| POST | `/api/sync/push` | signed in — batched outbox entries, scoped to the account |
| GET | `/api/sync/changes?since=<seq>` | signed in — what changed in scope after that cursor |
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

Workers' WebCrypto refuses PBKDF2 above 100000 iterations
(`NotSupportedError: iteration counts above 100000 are not supported`), so
`PBKDF2_ITERATIONS` is capped there in code (`clampIterations` in `src/auth.js`)
whatever the variable says. A higher number is not stronger here, it is a 500.

## Sync

A device records a trip or an expense locally and queues it in its own outbox.
When it has a connection it posts the outbox to `/api/sync/push`:

```json
{
  "deviceId": "dev_driver_a1",
  "entries": [
    {
      "clientId": "c_9f3...",
      "entity": "trip",
      "op": "upsert",
      "clientUpdatedAt": 1796686000000,
      "payload": { "vehicleId": "veh_a1", "startTime": 1796680000000, "priceMinor": 240000 }
    }
  ]
}
```

Each entry is answered on its own: `applied`, `duplicate`, `stale` or `rejected`
with a reason. One bad entry does not stop the batch.

- **Identity.** `(deviceId, clientId)` is the idempotency key. The first push
  stores which server row the entry became in `sync_client_ids`, so a retry after
  a lost response answers `duplicate` with that same row instead of creating a
  second trip. The phone writes that server id onto its local row, so an entry
  made offline keeps its identity when it lands.
- **Pull.** `GET /api/sync/changes?since=<cursor>` returns what changed after the
  cursor the device stored, oldest first, plus the new cursor. `since=0` is the
  first pull and returns a snapshot of everything in scope. Deletes travel as
  tombstones (`op: "delete"`) and rows are soft-deleted (`deleted_at`), so a
  device that was offline for a week learns about them.
- **Conflicts.** Last write wins on `clientUpdatedAt` against the row's
  `updated_at`, which the server sets from its own clock. An entry older than what
  the server already has comes back `stale` with the server row, and the client
  takes that row. A phone with a badly wrong clock can therefore lose its own
  edit; the honest fix is a server-time handshake on connect, which is not in this
  slice.
- **What sync does not do.** It captures trips and expenses; it does not approve
  them. A pushed trip may only be `draft`, `pending_review` or `cancelled`, and a
  pushed expense is always `pending`. Approving a trip is what creates a
  commission, and that stays out of the sync path so the money model is unchanged.
- **Tenant.** The owner comes from the signed-in account, never from the payload.
  A driver can only push his own rows and only his own car; an owner admin can
  push for a driver in his fleet; a super admin has to name `payload.ownerId`.

## Photos

### Receipt thumbnails without a bucket (the current deployment)

R2 is not enabled on this Cloudflare account, so the Worker runs with no `BUCKET`
binding. A receipt still reaches the owner: the phone shrinks the picture at save
time (JPEG, longest edge ~1024, at most 150 KB), base64s it, and sends it inside
the expense row as `thumbnail`. The full-size photo stays on the driver's phone.

- Server side: `expenses.thumbnail_b64` (migration 0004), exposed as `thumbnail`
  on every expense row in a sync answer. The ceiling is `MAX_THUMBNAIL_CHARS`
  (220000 base64 characters) in `src/sync.js`; a bigger value is refused, not
  truncated, and a value that is not valid base64 is dropped.
- Uploads need a bucket: `POST /api/attachments` answers 503
  `attachment_rejected` ("Photo storage is not configured on this deployment.")
  while `BUCKET` is unset, instead of failing in a way that looks like a bug.
- Moving to R2 later changes only where the bytes live: uncomment the
  `[[r2_buckets]]` block in `wrangler.toml`, and the phone uploads the full file
  through the same endpoint while the thumbnail keeps working as the preview.

### Full-size photos in R2 (when the account has R2)

A photo is uploaded as a plain binary body (no multipart), so a phone can stream
the file straight from its own storage:

```
POST /api/attachments?entityType=expense&entityId=exp_123&filename=receipt.jpg&mimeType=image/jpeg
body: <bytes, max 10 MB>
→ 201 {"attachment": {"id": "att_...", "url": "/api/attachments/att_.../content", ...}}
```

The row lands in `attachments` with an R2 key, and every expense row in a sync
answer carries its photos:

```json
"photos": [{ "id": "att_...", "url": "/api/attachments/att_.../content", "mimeType": "image/jpeg" }]
```

The download is scoped like every other read: an owner sees his fleet's photos, a
driver only the photos of his own trips and expenses, and anyone else gets 404.

Both sync answers also carry `serverTime`. The phone uses it as a clock handshake:
`offset = serverTime − phoneClock`, and every pushed entry is stamped with
`clientUpdatedAt + offset`, so a phone whose clock is hours off does not lose its
own edit to the last-write-wins rule.

## Tables (`migrations/0001_init.sql`)

`owners`, `drivers`, `vehicles`, `vehicle_assignments`, `commission_rules`,
`accounts`, `sessions`, `trips`, `trip_stops`, `expenses`, `attachments`,
`driver_financial_accounts`, `financial_transactions`, `statement_settlements`,
`statement_settlement_events`, `audit_logs`.

`migrations/0004_expense_thumbnails.sql` adds `thumbnail_b64` on expenses: the
receipt thumbnail that travels inside the expense row (see "Photos" below).

`migrations/0002_sync.sql` adds `deleted_at` on trips and expenses, plus
`sync_devices`, `sync_client_ids` and `sync_changes`.

Every tenant row carries `owner_id`. Money is integer minor units (piasters) and
the ledger is append-only; a commission row is created only on trip approval,
guarded by a partial unique index so a trip cannot be credited twice.

## Next slice

1. Wire the Angular demo to the same API (the Flutter app is wired already: it
   pushes its own outbox, uploads photos and shows a sync status line).
2. Sync the rest of the master data (owners, assignments, commission rules) and
   the driver statement, so the owner side is complete and not just trips and
   expenses.
3. Retry visibility: surface a failed entry in the app with its reason instead of
   only in the log.

Deploy (wrangler + D1 create + secrets) waits for the Cloudflare account
credentials.
