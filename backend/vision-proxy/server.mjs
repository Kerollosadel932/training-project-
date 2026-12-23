import { createServer } from 'node:http';
import { pathToFileURL } from 'node:url';
import { createCertProvider, verifyFirebaseIdToken } from './firebase_token.mjs';

const MAX_BODY_BYTES = 8 * 1024 * 1024;
const DATA_URL = /^data:image\/(jpeg|png|webp);base64,[A-Za-z0-9+/=]+$/;

export function loadConfig(env = process.env) {
  return {
    port: Number(env.PORT ?? 8787),
    upstreamUrl: env.UPSTREAM_URL ?? 'https://api.openai.com/v1/chat/completions',
    upstreamKey: env.UPSTREAM_API_KEY ?? '',
    model: env.VISION_MODEL ?? 'gpt-4o-mini',
    firebaseProjectId: env.FIREBASE_PROJECT_ID ?? '',
    requireAuth: (env.REQUIRE_AUTH ?? 'true') !== 'false',
    allowedOrigins: (env.ALLOWED_ORIGINS ?? '')
      .split(',')
      .map((s) => s.trim())
      .filter(Boolean),
    upstreamTimeoutMs: Number(env.UPSTREAM_TIMEOUT_MS ?? 25000),
    rateLimitPerMinute: Number(env.RATE_LIMIT_PER_MINUTE ?? 10),
    maxTrackedKeys: Number(env.MAX_TRACKED_KEYS ?? 5000),
  };
}

/** Returns an error string if the client body is not a single image request. */
export function validateBody(body) {
  const messages = body?.messages;
  if (!Array.isArray(messages) || messages.length !== 1) return 'expected exactly one message';
  const content = messages[0]?.content;
  if (!Array.isArray(content) || content.length !== 2) return 'expected text and image parts';
  const text = content.find((p) => p?.type === 'text');
  const image = content.find((p) => p?.type === 'image_url');
  if (!text || typeof text.text !== 'string' || text.text.length > 1000) return 'invalid text part';
  if (!image || typeof image.image_url?.url !== 'string') return 'invalid image part';
  if (!DATA_URL.test(image.image_url.url)) return 'image must be a base64 JPEG, PNG, or WebP data URL';
  return null;
}

function send(res, status, payload, headers = {}) {
  const body = JSON.stringify(payload);
  res.writeHead(status, {
    'Content-Type': 'application/json',
    'Content-Length': Buffer.byteLength(body),
    ...headers,
  });
  res.end(body);
}

async function readBody(req) {
  const chunks = [];
  let size = 0;
  for await (const chunk of req) {
    size += chunk.length;
    if (size > MAX_BODY_BYTES) {
      const err = new Error('too large');
      err.status = 413;
      throw err;
    }
    chunks.push(chunk);
  }
  return Buffer.concat(chunks).toString('utf8');
}

export function createHandler(config, deps = {}) {
  const fetchImpl = deps.fetch ?? fetch;
  const getCerts = deps.getCerts ?? createCertProvider(fetchImpl);
  const now = deps.now ?? (() => Date.now());
  const hits = new Map();
  if (deps.hitsForTest) deps.hitsForTest(hits);

  function rateLimited(key) {
    const windowStart = now() - 60_000;
    const recent = (hits.get(key) ?? []).filter((t) => t > windowStart);
    if (recent.length >= config.rateLimitPerMinute) {
      hits.set(key, recent);
      return true;
    }
    recent.push(now());
    hits.set(key, recent);
    if (hits.size > config.maxTrackedKeys) {
      // Drop callers with no recent requests so the map cannot grow forever.
      for (const [k, times] of hits) {
        if (k !== key && times.every((t) => t <= windowStart)) hits.delete(k);
      }
    }
    return false;
  }

  return async function handler(req, res) {
    const origin = req.headers.origin;
    const cors = {};
    if (origin && config.allowedOrigins.includes(origin)) {
      cors['Access-Control-Allow-Origin'] = origin;
      cors['Vary'] = 'Origin';
      cors['Access-Control-Allow-Headers'] = 'Content-Type, Authorization';
      cors['Access-Control-Allow-Methods'] = 'POST, OPTIONS';
    }

    if (req.method === 'GET' && req.url === '/healthz') return send(res, 200, { ok: true }, cors);
    if (req.method === 'OPTIONS') {
      res.writeHead(204, cors);
      return res.end();
    }
    if (req.method !== 'POST' || req.url !== '/describe') {
      return send(res, 404, { error: 'not found' }, cors);
    }
    if (!config.upstreamKey) {
      return send(res, 503, { error: 'service is not configured' }, cors);
    }

    let rateKey = req.socket?.remoteAddress ?? 'unknown';
    if (config.requireAuth) {
      const header = req.headers.authorization ?? '';
      const token = header.startsWith('Bearer ') ? header.slice(7) : '';
      try {
        const claims = await verifyFirebaseIdToken(token, {
          projectId: config.firebaseProjectId,
          getCerts,
          nowSeconds: Math.floor(now() / 1000),
        });
        rateKey = claims.sub;
      } catch {
        return send(res, 401, { error: 'sign in required' }, cors);
      }
    }
    if (rateLimited(rateKey)) {
      return send(res, 429, { error: 'too many requests' }, { 'Retry-After': '60', ...cors });
    }

    let body;
    try {
      body = JSON.parse(await readBody(req));
    } catch (err) {
      if (err.status === 413) return send(res, 413, { error: 'image too large' }, cors);
      return send(res, 400, { error: 'invalid JSON' }, cors);
    }
    const problem = validateBody(body);
    if (problem) return send(res, 400, { error: problem }, cors);

    // The client may not choose the model or any other upstream parameter.
    const upstreamBody = {
      model: config.model,
      response_format: { type: 'json_object' },
      max_tokens: 400,
      messages: body.messages,
    };

    try {
      const upstream = await fetchImpl(config.upstreamUrl, {
        method: 'POST',
        headers: {
          'Content-Type': 'application/json',
          Authorization: `Bearer ${config.upstreamKey}`,
        },
        body: JSON.stringify(upstreamBody),
        signal: AbortSignal.timeout(config.upstreamTimeoutMs),
      });
      const text = await upstream.text();
      if (upstream.status === 429) return send(res, 429, { error: 'provider busy' }, cors);
      if (!upstream.ok) return send(res, 502, { error: 'provider error' }, cors);
      res.writeHead(200, { 'Content-Type': 'application/json', ...cors });
      return res.end(text);
    } catch (err) {
      if (err?.name === 'TimeoutError' || err?.name === 'AbortError') {
        return send(res, 504, { error: 'provider timeout' }, cors);
      }
      return send(res, 502, { error: 'provider unreachable' }, cors);
    }
  };
}

if (import.meta.url === pathToFileURL(process.argv[1] ?? '').href) {
  const config = loadConfig();
  if (!config.upstreamKey) console.warn('UPSTREAM_API_KEY is not set; /describe will return 503.');
  if (config.requireAuth && !config.firebaseProjectId) {
    console.warn('REQUIRE_AUTH is on but FIREBASE_PROJECT_ID is not set; every request will be rejected.');
  }
  createServer(createHandler(config)).listen(config.port, () => {
    console.log(`guidepath-vision-proxy listening on :${config.port}`);
  });
}
