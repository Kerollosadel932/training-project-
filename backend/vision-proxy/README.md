# SightPath vision proxy (Gemini)

A small Node 20+ server (no npm dependencies) that sits between the SightPath Flutter app and the
Google Gemini Developer API (`generateContent`) so `GEMINI_API_KEY` never ships inside the Flutter app.

## What it does

- `POST /describe` accepts the app's existing request format (one text part plus one base64 JPEG/PNG/WebP data URL).
- Verifies the caller's **Firebase ID token** (RS256, audience and issuer for `FIREBASE_PROJECT_ID`).
- Converts the uploaded image to Gemini `inlineData` (`mimeType` + base64 `data`) and calls `models/{GEMINI_MODEL}:generateContent` with the `x-goog-api-key` header.
- Ignores any model or parameters chosen by the client; enforces `GEMINI_MODEL`, `responseMimeType: "application/json"`, and `maxOutputTokens: 1024`.
- Returns `{ "choices": [{ "message": { "content": "..." } }] }` so the Flutter app requires no API contract changes.
- Rate-limits per user (`RATE_LIMIT_PER_MINUTE`), caps body size at 8 MB, and times out the Gemini call (`GEMINI_TIMEOUT_MS`).
- Maps Gemini failures (including invalid/empty responses) to 429 / 502 / 504 without returning upstream response bodies.
- `GET /healthz` returns `{"ok":true}`.
- Listens on `0.0.0.0` and `process.env.PORT` (default `8787`).

## Run locally

```powershell
cd backend\vision-proxy
$env:GEMINI_API_KEY = "<your Gemini API key>"
$env:FIREBASE_PROJECT_ID = "guidepath-9b356"
npm start
```

For quick local testing without a signed-in user you may set `$env:REQUIRE_AUTH = "false"`. Never do this on a public host.

## Deploy on Vercel

This directory includes `vercel.json` and zero-dependency Web Standard entrypoints at `api/describe.mjs` and `api/healthz.mjs` that reuse `server.mjs`.

1. **CLI deployment** (from `backend/vision-proxy`):
   ```powershell
   cd backend\vision-proxy
   vercel login
   vercel link
   ```
   Or import the repo in the Vercel Dashboard with **Root Directory** set to `backend/vision-proxy` and **Framework Preset** set to **Other**.
2. **Set Environment Variables** (mark `GEMINI_API_KEY` as a Secret; add for Production and Preview if needed):
   - `GEMINI_API_KEY` *(secret, server only)*
   - `FIREBASE_PROJECT_ID=guidepath-9b356`
   - `REQUIRE_AUTH=true`
   - `GEMINI_MODEL=gemini-3.5-flash-lite` *(recommended instead of deprecated `gemini-2.5-flash`)*
   - Optional: `ALLOWED_ORIGINS` (comma-separated Web origins), `RATE_LIMIT_PER_MINUTE`, `GEMINI_TIMEOUT_MS`, `MAX_TRACKED_KEYS`.
3. **Deploy to production:**
   ```powershell
   vercel --prod
   ```
4. Verify `https://YOUR-VERCEL-HOST/healthz` returns `{"ok":true}`, then run/build Flutter with:
   ```powershell
   flutter run --dart-define=VISION_API_URL=https://YOUR-VERCEL-HOST/describe
   ```

Vercel notes:
- Request bodies on Vercel Functions are capped at **4.5 MB** (returning `413` for larger base64 photos).
- The built-in rate limiter is in-memory per instance, so it resets on cold starts and is not shared across concurrent instances. Use Vercel Firewall rate limiting or shared storage (such as Upstash Redis) if you need strict global limits.

## Deploy on Render

- **Service Type:** Web Service
- **Runtime:** Node (`>=20`)
- **Root Directory:** `backend/vision-proxy`
- **Build Command:** *(leave empty — zero dependencies)*
- **Start Command:** `npm start`
- **Health Check Path:** `/healthz`
- **Environment variables:**
  - `GEMINI_API_KEY` *(secret, server only)*
  - `FIREBASE_PROJECT_ID=guidepath-9b356`
  - Optional: `GEMINI_MODEL` (default `gemini-2.5-flash`), `GEMINI_API_BASE_URL`, `REQUIRE_AUTH` (default `true`), `ALLOWED_ORIGINS` (Web builds only), `RATE_LIMIT_PER_MINUTE` (default `10`), `GEMINI_TIMEOUT_MS` (default `25000`), `MAX_TRACKED_KEYS` (default `5000`).

Then build/run the Flutter app with `--dart-define=VISION_API_URL=https://YOUR-RENDER-HOST/describe`.

## Tests

```powershell
cd backend\vision-proxy
npm test
```
