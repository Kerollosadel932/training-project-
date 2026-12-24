import { createServer } from 'node:http';
import { pathToFileURL } from 'node:url';
import { createCertProvider, verifyFirebaseIdToken } from './firebase_token.mjs';

const MAX_BODY_BYTES = 8 * 1024 * 1024;
const DATA_URL = /^data:(image\/(?:jpeg|png|webp));base64,([A-Za-z0-9+/=]+)$/;
const DEFAULT_GEMINI_API_BASE_URL = 'https://generativelanguage.googleapis.com/v1beta';
const DEFAULT_GEMINI_MODEL = 'gemini-2.5-flash';

export function loadConfig(env = process.env) {
  const parsedPort = env.PORT ? Number(env.PORT) : 8787;
  return {
    port: Number.isFinite(parsedPort) && parsedPort > 0 ? parsedPort : 8787,
    geminiApiBaseUrl: (env.GEMINI_API_BASE_URL ?? DEFAULT_GEMINI_API_BASE_URL).replace(/\/+$/, ''),
    geminiApiKey: env.GEMINI_API_KEY ?? '',
    model: (env.GEMINI_MODEL ?? DEFAULT_GEMINI_MODEL).trim() || DEFAULT_GEMINI_MODEL,
    firebaseProjectId: env.FIREBASE_PROJECT_ID ?? '',
    requireAuth: (env.REQUIRE_AUTH ?? 'true') !== 'false',
    allowedOrigins: (env.ALLOWED_ORIGINS ?? '')
      .split(',')
      .map((s) => s.trim())
      .filter(Boolean),
    upstreamTimeoutMs: Number(env.GEMINI_TIMEOUT_MS ?? 25000),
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

/** Converts the validated `/describe` client body into a Gemini generateContent request body. */
export function buildGeminiRequest(body) {
  const content = body.messages[0].content;
  const textPart = content.find((p) => p?.type === 'text');
  const imagePart = content.find((p) => p?.type === 'image_url');
  const match = DATA_URL.exec(imagePart.image_url.url);
  if (!match) return null;
  const [, mimeType, data] = match;
  return {
    contents: [
      {
        role: 'user',
        parts: [
          { text: textPart.text },
          { inlineData: { mimeType, data } },
        ],
      },
    ],
    generationConfig: {
      responseMimeType: 'application/json',
      maxOutputTokens: 1024,
    },
  };
}

/** Extracts the text output from a Gemini generateContent response payload. */
export function extractGeminiText(payload) {
  const candidates = payload?.candidates;
  if (!Array.isArray(candidates) || candidates.length === 0) return null;
  const parts = candidates[0]?.content?.parts;
  if (!Array.isArray(parts)) return null;
  const text = parts
    .filter((part) => !part?.thought && typeof part?.text === 'string')
    .map((part) => part.text)
    .join('')
    .trim();
  return text.length > 0 ? text : null;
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

async function readWebBody(request) {
  if (!request.body) return '';
  const reader = request.body.getReader();
  const chunks = [];
  let size = 0;
  try {
    while (true) {
      const { done, value } = await reader.read();
      if (done) break;
      size += value.byteLength;
      if (size > MAX_BODY_BYTES) {
        const err = new Error('too large');
        err.status = 413;
        throw err;
      }
      chunks.push(Buffer.from(value));
    }
  } catch (err) {
    if (err?.status === 413) {
      await reader.cancel().catch(() => {});
    }
    throw err;
  }
  return Buffer.concat(chunks).toString('utf8');
}

function createCoreHandler(config, deps = {}) {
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

  return async function handleCore({ method, pathname, getHeader, remoteAddress, readRawBody }) {
    const origin = getHeader('origin');
    const cors = {};
    if (origin && config.allowedOrigins.includes(origin)) {
      cors['Access-Control-Allow-Origin'] = origin;
      cors['Vary'] = 'Origin';
      cors['Access-Control-Allow-Headers'] = 'Content-Type, Authorization';
      cors['Access-Control-Allow-Methods'] = 'POST, OPTIONS';
    }

    if (method === 'GET' && pathname === '/healthz') {
      return { status: 200, headers: cors, body: { ok: true } };
    }
    if (method === 'OPTIONS') {
      return { status: 204, headers: cors, body: null };
    }
    if (method !== 'POST' || pathname !== '/describe') {
      return { status: 404, headers: cors, body: { error: 'not found' } };
    }
    if (!config.geminiApiKey) {
      return { status: 503, headers: cors, body: { error: 'service is not configured' } };
    }

    let rateKey = remoteAddress ?? 'unknown';
    if (config.requireAuth) {
      const header = getHeader('authorization') ?? '';
      const token = header.startsWith('Bearer ') ? header.slice(7) : '';
      try {
        const claims = await verifyFirebaseIdToken(token, {
          projectId: config.firebaseProjectId,
          getCerts,
          nowSeconds: Math.floor(now() / 1000),
        });
        rateKey = claims.sub;
      } catch {
        return { status: 401, headers: cors, body: { error: 'sign in required' } };
      }
    }
    if (rateLimited(rateKey)) {
      return {
        status: 429,
        headers: { 'Retry-After': '60', ...cors },
        body: { error: 'too many requests' },
      };
    }

    let body;
    try {
      body = JSON.parse(await readRawBody());
    } catch (err) {
      if (err?.status === 413) {
        return { status: 413, headers: cors, body: { error: 'image too large' } };
      }
      return { status: 400, headers: cors, body: { error: 'invalid JSON' } };
    }
    const problem = validateBody(body);
    if (problem) return { status: 400, headers: cors, body: { error: problem } };

    // The client may not choose the model or any other Gemini parameter.
    const geminiBody = buildGeminiRequest(body);
    if (!geminiBody) return { status: 400, headers: cors, body: { error: 'invalid image part' } };
    const endpoint = `${config.geminiApiBaseUrl}/models/${encodeURIComponent(config.model)}:generateContent`;

    try {
      const upstream = await fetchImpl(endpoint, {
        method: 'POST',
        headers: {
          'Content-Type': 'application/json',
          'x-goog-api-key': config.geminiApiKey,
        },
        body: JSON.stringify(geminiBody),
        signal: AbortSignal.timeout(config.upstreamTimeoutMs),
      });
      const text = await upstream.text();
      if (upstream.status === 429) {
        return { status: 429, headers: cors, body: { error: 'provider busy' } };
      }
      if (!upstream.ok) {
        console.error('gemini upstream error', { status: upstream.status, model: config.model });
        return { status: 502, headers: cors, body: { error: 'provider error' } };
      }

      let parsed;
      try {
        parsed = JSON.parse(text);
      } catch {
        console.error('gemini invalid JSON response');
        return { status: 502, headers: cors, body: { error: 'provider error' } };
      }
      const content = extractGeminiText(parsed);
      if (!content) {
        console.error('gemini empty content response');
        return { status: 502, headers: cors, body: { error: 'provider error' } };
      }

      // Preserve the existing /describe response format expected by Flutter.
      return { status: 200, headers: cors, body: { choices: [{ message: { content } }] } };
    } catch (err) {
      if (err?.name === 'TimeoutError' || err?.name === 'AbortError') {
        console.error('gemini upstream timeout');
        return { status: 504, headers: cors, body: { error: 'provider timeout' } };
      }
      console.error('gemini upstream unreachable', { name: err?.name ?? 'Error' });
      return { status: 502, headers: cors, body: { error: 'provider unreachable' } };
    }
  };
}

export function createHandler(config, deps = {}) {
  const handleCore = createCoreHandler(config, deps);
  return async function handler(req, res) {
    const result = await handleCore({
      method: req.method,
      pathname: req.url,
      getHeader: (name) => {
        const value = req.headers[name];
        return Array.isArray(value) ? value[0] : value;
      },
      remoteAddress: req.socket?.remoteAddress ?? 'unknown',
      readRawBody: () => readBody(req),
    });
    if (result.body === null) {
      res.writeHead(result.status, result.headers);
      return res.end();
    }
    return send(res, result.status, result.body, result.headers);
  };
}

/** Web-standard Request/Response handler for serverless platforms such as Vercel. */
export function createWebHandler(config, deps = {}, pathnameOverride) {
  const handleCore = createCoreHandler(config, deps);
  return async function webHandler(request) {
    const forwarded = request.headers.get('x-forwarded-for');
    const remoteAddress =
      forwarded?.split(',')[0]?.trim() || request.headers.get('x-real-ip') || 'unknown';
    const result = await handleCore({
      method: request.method,
      pathname: pathnameOverride ?? new URL(request.url).pathname,
      getHeader: (name) => request.headers.get(name) ?? undefined,
      remoteAddress,
      readRawBody: () => readWebBody(request),
    });
    if (result.body === null) {
      return new Response(null, { status: result.status, headers: result.headers });
    }
    return new Response(JSON.stringify(result.body), {
      status: result.status,
      headers: { 'Content-Type': 'application/json', ...result.headers },
    });
  };
}

if (import.meta.url === pathToFileURL(process.argv[1] ?? '').href) {
  const config = loadConfig();
  if (!config.geminiApiKey) console.warn('GEMINI_API_KEY is not set; /describe will return 503.');
  if (config.requireAuth && !config.firebaseProjectId) {
    console.warn('REQUIRE_AUTH is on but FIREBASE_PROJECT_ID is not set; every request will be rejected.');
  }
  createServer(createHandler(config)).listen(config.port, '0.0.0.0', () => {
    console.log(`guidepath-vision-proxy listening on 0.0.0.0:${config.port} (model: ${config.model})`);
  });
}
