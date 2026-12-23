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
