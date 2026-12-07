# eTrack integration

Source of truth: https://etrack.vip/api.jsp (fetched 2026-12-05). Host:
`https://api.etrack.vip`. Only documented endpoints are used; the web app is
never scraped and no device command endpoint is implemented.

## Authentication
`GET /api/authorization?time=<unix seconds>&account=<account>&signature=<sig>`
where `signature = md5(md5(password) + time)`, lowercase hex. The token is
valid for 7200 s; the client refreshes five minutes before expiry and retries
once on 401. Credentials live in the platform keystore on the admin device only.

Unit test pins the documented example: password `Abc@34590`, time `1556243443`
-> `3844afd2c3bf68f0f3f4aa0a9ee8ee6c`.

## Endpoints used
| Purpose | Endpoint | Documented limit |
| --- | --- | --- |
| Devices | `GET /api/device/list` | 500 devices per account |
| Device details | `GET /api/device/detail` | 100 IMEIs per request |
| Live position | `GET /api/track` | 100 IMEIs per request |
| Playback | `GET /api/playback` | 1000 records per response |
| Alarms | `GET /api/alarm/list2` | 100 records per response |
| Mileage | `GET /api/device/mileage` | 7 days, boundaries on :00/:30 |

## Normalisation
`/api/track` returns `accstatus` (1 on, 0 off, -1 none), `speed` in km/h,
`gpstime`/`servertime`/`hearttime` in unix seconds. Playback returns
`longitude,latitude,gpstime,speed,course` separated by `;`. Mileage returns
kilometres as a double, while track mileage is metres; the two are stored in
separate columns and never overwritten.

Invalid coordinates, missing GPS time and zeroed positions are stored as
invalid samples with a reason, never silently dropped and never shown as live.

## Polling
Interval is configurable, default conservative. Batches are chunked to the
documented limits. No rate limit is assumed: the client uses exponential
backoff on errors and records the last successful call time. Webhooks are not
assumed.

## Verification status
**Not verified against the live provider.** No eTrack account credentials exist
yet. Everything above is exercised only by unit tests with recorded shapes.
A real integration test (device list -> one IMEI -> track -> playback -> map)
must be run with real credentials before this is called working.
