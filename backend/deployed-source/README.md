# Fleet app — state after the Dec 26 sandbox reset

Local source was lost in a sandbox reset (the previous box held ~/projects/driver-management
with local-only commits). What exists now:

- /workspace/dm  — git clone of github.com/AhmedTaher2002/driver-management, branch main,
  last commit 2df1382 "Administration side: owners, limits, guarded delete, tenant isolation"
  (Dec 8, 2026). This is the last source state that was pushed anywhere.
- /workspace/recovered/driver-management.index.js — the deployed Worker bundle, downloaded
  from the Cloudflare API (GET /accounts/<id>/workers/scripts/driver-management). 109 KB,
  unminified esbuild output with "// src/<file>" markers for 12 modules. Prod and staging
  are byte-identical. It is NEWER than the repo: it contains src/media.js, PATCH
  /api/vehicles/:id and /api/vehicles/:id/photos, which the repo does not.
- /workspace/recovered/split/ — that bundle split back into per-module files.

Deployed and healthy (verified Dec 26 12:0x):
- https://driver-management.pages.dev (web, build main-JFGDAFAC.js)
- https://driver-management.ahmed-taher-salah-1.workers.dev/api/health
- https://driver-management-staging.ahmed-taher-salah-1.workers.dev/api/health
- Staging D1 has: owner uiowner / ui-owner-pass-1, driver "سيد حسن", vehicle "نقل 128",
  1 trip, 1 expense.

Cloudflare API token for deploys: `tools vault write-file --name='Cloudflare API token
(fleet deploy)' --key=password` writes it to a file in the workspace box
(/home/sandbox/.vault/cloudflare-api-token-fleet-deploy-1ad6d2/password). Account id
4e920e2d45bc7f2e49669dd01d88bb4f. Delete the file when done.

Backend tests: `cd /workspace/dm/backend && npm ci && npm test` -> 73/73 pass (Dec 26).
