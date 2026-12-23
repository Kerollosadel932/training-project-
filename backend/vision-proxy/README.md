# GuidePath vision proxy

A small Node 20+ server (no npm dependencies) that sits between the GuidePath app and an
OpenAI-compatible vision API so the provider key never ships inside the Flutter app.

## What it does

- `POST /describe` accepts the app's request (one text part plus one base64 JPEG/PNG/WebP data URL).
- Verifies the caller's **Firebase ID token** (RS256, audience and issuer for `FIREBASE_PROJECT_ID`).
- Ignores any model or parameters chosen by the client; uses `VISION_MODEL` and a fixed token limit.
- Rate-limits per user (`RATE_LIMIT_PER_MINUTE`), caps body size at 8 MB, times out the provider call.
- Maps provider failures to 429 / 502 / 504 without returning provider response bodies.
- `GET /healthz` returns `{"ok":true}`.

## Run locally

```powershell
cd backend\vision-proxy
$env:UPSTREAM_API_KEY = "<your provider key>"
$env:FIREBASE_PROJECT_ID = "guidepath-9b356"
node server.mjs
```

For quick local testing without a signed-in user you may set `$env:REQUIRE_AUTH = "false"`. Never do this on a public host.

## Deploy

Any host that runs Node 20+ and provides HTTPS works (for example Render, Fly.io, Railway or a VM behind a TLS proxy).
Set the variables from `.env.example` in the host's secret/environment settings. Some providers charge per request,
and hosting may have a cost; you must choose and authorize both.

Then build the app with `--dart-define=VISION_API_URL=https://YOUR-HOST/describe`.

## Tests

```powershell
cd backend\vision-proxy
npm test
```
