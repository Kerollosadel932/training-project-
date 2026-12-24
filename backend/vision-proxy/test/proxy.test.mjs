import test from 'node:test';
import assert from 'node:assert/strict';
import { createServer } from 'node:http';
import { generateKeyPairSync, sign } from 'node:crypto';
import {
  buildGeminiRequest,
  createHandler,
  createWebHandler,
  extractGeminiText,
  loadConfig,
  validateBody,
} from '../server.mjs';
import { verifyFirebaseIdToken } from '../firebase_token.mjs';

const PROJECT = 'demo-project';
const { publicKey, privateKey } = generateKeyPairSync('rsa', { modulusLength: 2048 });
const publicPem = publicKey.export({ type: 'spki', format: 'pem' });
const getCerts = async () => ({ kid1: publicPem });

const b64url = (v) => Buffer.from(typeof v === 'string' ? v : JSON.stringify(v)).toString('base64url');

function makeToken(overrides = {}, header = { alg: 'RS256', kid: 'kid1' }, key = privateKey) {
  const now = Math.floor(Date.now() / 1000);
  const claims = {
    aud: PROJECT,
    iss: `https://securetoken.google.com/${PROJECT}`,
    sub: 'user-1',
    iat: now - 10,
    exp: now + 3600,
    ...overrides,
  };
  const data = `${b64url(header)}.${b64url(claims)}`;
  const sig = sign('RSA-SHA256', Buffer.from(data), key).toString('base64url');
  return `${data}.${sig}`;
}

const PNG_URL = 'data:image/png;base64,iVBORw0KGgo=';
const JPEG_URL = 'data:image/jpeg;base64,/9j/4AAQ=';
const WEBP_URL = 'data:image/webp;base64,UklGRh4A=';
const goodBody = (imageUrl = PNG_URL) => ({
  model: 'client-chosen-model',
  messages: [
    {
      role: 'user',
      content: [
        { type: 'text', text: 'Describe this scene' },
        { type: 'image_url', image_url: { url: imageUrl } },
      ],
    },
  ],
});

async function withProxy(configOverrides, upstreamImpl, run) {
  const calls = [];
  const fetchImpl = async (url, init) => {
    calls.push({ url, init });
    return upstreamImpl(url, init);
  };
  const config = {
    ...loadConfig({}),
    geminiApiKey: 'server-gemini-secret',
    firebaseProjectId: PROJECT,
    ...configOverrides,
  };
  const server = createServer(createHandler(config, { fetch: fetchImpl, getCerts }));
  await new Promise((r) => server.listen(0, r));
  const base = `http://127.0.0.1:${server.address().port}`;
  try {
    await run(base, calls);
  } finally {
    await new Promise((r) => server.close(r));
  }
}

const okUpstream = async () =>
  new Response(
    JSON.stringify({
      candidates: [
        {
          content: {
            parts: [{ text: '{"description":"A desk.","items":["desk"]}' }],
          },
        },
      ],
    }),
    { status: 200 },
  );

const post = (base, body, token) =>
  fetch(`${base}/describe`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', ...(token ? { Authorization: `Bearer ${token}` } : {}) },
    body: typeof body === 'string' ? body : JSON.stringify(body),
  });

test('verifyFirebaseIdToken accepts a valid token', async () => {
  const claims = await verifyFirebaseIdToken(makeToken(), { projectId: PROJECT, getCerts });
  assert.equal(claims.sub, 'user-1');
});

test('verifyFirebaseIdToken rejects bad tokens', async () => {
  const opts = { projectId: PROJECT, getCerts };
  const other = generateKeyPairSync('rsa', { modulusLength: 2048 }).privateKey;
  const now = Math.floor(Date.now() / 1000);
  await assert.rejects(verifyFirebaseIdToken('not-a-jwt', opts), /malformed/);
  await assert.rejects(verifyFirebaseIdToken(makeToken({ aud: 'other' }), opts), /audience/);
  await assert.rejects(verifyFirebaseIdToken(makeToken({ iss: 'https://evil' }), opts), /issuer/);
  await assert.rejects(verifyFirebaseIdToken(makeToken({ exp: now - 5 }), opts), /expired/);
  await assert.rejects(verifyFirebaseIdToken(makeToken({ sub: '' }), opts), /subject/);
  await assert.rejects(verifyFirebaseIdToken(makeToken({}, undefined, other), opts), /signature/);
  await assert.rejects(verifyFirebaseIdToken(makeToken({}, { alg: 'RS256', kid: 'nope' }), opts), /unknown signing key/);
  await assert.rejects(verifyFirebaseIdToken(makeToken({}, { alg: 'none', kid: 'kid1' }), opts), /algorithm/);
});

test('validateBody accepts a single text+image request and rejects others', () => {
  assert.equal(validateBody(goodBody()), null);
  assert.match(validateBody({}), /exactly one message/);
  const extra = goodBody();
  extra.messages.push(extra.messages[0]);
  assert.match(validateBody(extra), /exactly one message/);
  const remote = goodBody();
  remote.messages[0].content[1].image_url.url = 'https://evil.example/x.png';
  assert.match(validateBody(remote), /data URL/);
});

test('loadConfig uses Gemini defaults and handles empty PORT', () => {
  const cfg = loadConfig({ GEMINI_API_KEY: 'k', PORT: '' });
  assert.equal(cfg.port, 8787);
  assert.equal(cfg.model, 'gemini-2.5-flash');
  assert.equal(cfg.geminiApiKey, 'k');
  assert.equal(cfg.geminiApiBaseUrl, 'https://generativelanguage.googleapis.com/v1beta');
  assert.equal(cfg.requireAuth, true);
  assert.equal(cfg.upstreamTimeoutMs, 25000);
});

test('forwards JPEG, PNG, and WebP images as Gemini inlineData and preserves /describe response', async () => {
  const cases = [
    [JPEG_URL, 'image/jpeg', '/9j/4AAQ='],
    [PNG_URL, 'image/png', 'iVBORw0KGgo='],
    [WEBP_URL, 'image/webp', 'UklGRh4A='],
  ];
  for (const [dataUrl, expectedMime, expectedData] of cases) {
    await withProxy({ model: 'gemini-2.5-flash' }, okUpstream, async (base, calls) => {
      const res = await post(base, goodBody(dataUrl), makeToken());
      assert.equal(res.status, 200);
      const json = await res.json();
      assert.equal(json.choices[0].message.content, '{"description":"A desk.","items":["desk"]}');
      assert.equal(calls.length, 1);
      assert.equal(
        calls[0].url,
        'https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash:generateContent',
      );
      assert.equal(calls[0].init.headers['x-goog-api-key'], 'server-gemini-secret');
      assert.equal(calls[0].init.headers.Authorization, undefined);
      const sent = JSON.parse(calls[0].init.body);
      assert.equal(sent.model, undefined);
      assert.equal(sent.contents[0].parts[0].text, 'Describe this scene');
      assert.deepEqual(sent.contents[0].parts[1].inlineData, {
        mimeType: expectedMime,
        data: expectedData,
      });
      assert.equal(sent.generationConfig.responseMimeType, 'application/json');
      assert.equal(sent.generationConfig.maxOutputTokens, 1024);
    });
  }
});

test('buildGeminiRequest and extractGeminiText ignore thought parts and handle empty responses', () => {
  assert.equal(buildGeminiRequest(goodBody(JPEG_URL)).contents[0].parts[1].inlineData.mimeType, 'image/jpeg');
  assert.equal(extractGeminiText({ candidates: [] }), null);
  assert.equal(
    extractGeminiText({
      candidates: [
        {
          content: {
            parts: [
              { thought: true, text: 'internal reasoning' },
              { text: '{"description":"A chair.","items":["chair"]}' },
            ],
          },
        },
      ],
    }),
    '{"description":"A chair.","items":["chair"]}',
  );
});

test('rejects requests without a valid Firebase token', async () => {
  await withProxy({}, okUpstream, async (base, calls) => {
    assert.equal((await post(base, goodBody())).status, 401);
    assert.equal((await post(base, goodBody(), 'garbage')).status, 401);
    assert.equal(calls.length, 0);
  });
});

test('returns 503 when GEMINI_API_KEY is not configured', async () => {
  await withProxy({ geminiApiKey: '' }, okUpstream, async (base) => {
    assert.equal((await post(base, goodBody(), makeToken())).status, 503);
  });
});

test('returns 400 for malformed JSON and invalid bodies', async () => {
  await withProxy({}, okUpstream, async (base, calls) => {
    assert.equal((await post(base, '{nope', makeToken())).status, 400);
    assert.equal((await post(base, { messages: [] }, makeToken())).status, 400);
    assert.equal(calls.length, 0);
  });
});

test('maps Gemini failures and invalid payloads without leaking upstream bodies', async () => {
  const cases = [
    [async () => new Response('secret provider detail', { status: 500 }), 502],
    [async () => new Response('busy', { status: 429 }), 429],
    [async () => new Response('not json', { status: 200 }), 502],
    [async () => new Response(JSON.stringify({ candidates: [] }), { status: 200 }), 502],
    [async () => { throw new TypeError('fetch failed'); }, 502],
    [async () => { const e = new Error('t'); e.name = 'TimeoutError'; throw e; }, 504],
  ];
  for (const [impl, expected] of cases) {
    await withProxy({}, impl, async (base) => {
      const res = await post(base, goodBody(), makeToken());
      assert.equal(res.status, expected);
      assert.doesNotMatch(await res.text(), /secret provider detail/);
    });
  }
});

test('rate limits per user', async () => {
  await withProxy({ rateLimitPerMinute: 2 }, okUpstream, async (base) => {
    assert.equal((await post(base, goodBody(), makeToken())).status, 200);
    assert.equal((await post(base, goodBody(), makeToken())).status, 200);
    const third = await post(base, goodBody(), makeToken());
    assert.equal(third.status, 429);
    assert.equal(third.headers.get('retry-after'), '60');
  });
});

test('only echoes CORS headers for allowed origins', async () => {
  await withProxy({ allowedOrigins: ['https://app.example'] }, okUpstream, async (base) => {
    const allowed = await fetch(`${base}/healthz`, { headers: { Origin: 'https://app.example' } });
    assert.equal(allowed.headers.get('access-control-allow-origin'), 'https://app.example');
    const denied = await fetch(`${base}/healthz`, { headers: { Origin: 'https://evil.example' } });
    assert.equal(denied.headers.get('access-control-allow-origin'), null);
  });
});

test('unknown routes return 404', async () => {
  await withProxy({}, okUpstream, async (base) => {
    assert.equal((await fetch(`${base}/nope`)).status, 404);
  });
});

test('prunes idle rate-limit entries so memory stays bounded', async () => {
  let hits;
  let clock = 1_000_000;
  const config = { ...loadConfig({}), geminiApiKey: 'k', firebaseProjectId: PROJECT, requireAuth: false, maxTrackedKeys: 2 };
  const handler = createHandler(config, {
    fetch: async () => okUpstream(),
    getCerts,
    now: () => clock,
    hitsForTest: (m) => { hits = m; },
  });
  const server = createServer(handler);
  await new Promise((r) => server.listen(0, r));
  const base = `http://127.0.0.1:${server.address().port}`;
  try {
    for (const addr of ['a', 'b', 'c']) {
      // requireAuth=false keys by remote address, so seed distinct keys directly.
      hits.set(addr, [clock - 120_000]);
    }
    assert.equal(hits.size, 3);
    const res = await post(base, goodBody());
    assert.equal(res.status, 200);
    assert.ok(hits.size <= 2, `expected pruning, size=${hits.size}`);
  } finally {
    await new Promise((r) => server.close(r));
  }
});

test('createWebHandler serves Vercel-style /healthz, /describe, CORS preflight, and auth errors', async () => {
  const calls = [];
  const config = {
    ...loadConfig({}),
    geminiApiKey: 'server-gemini-secret',
    firebaseProjectId: PROJECT,
    allowedOrigins: ['https://app.example'],
  };
  const deps = {
    fetch: async (url, init) => {
      calls.push({ url, init });
      return okUpstream();
    },
    getCerts,
  };
  const healthHandler = createWebHandler(config, deps, '/healthz');
  const describeHandler = createWebHandler(config, deps, '/describe');

  const health = await healthHandler(new Request('https://proxy.vercel.app/api/healthz'));
  assert.equal(health.status, 200);
  assert.deepEqual(await health.json(), { ok: true });

  const preflight = await describeHandler(
    new Request('https://proxy.vercel.app/api/describe', {
      method: 'OPTIONS',
      headers: { Origin: 'https://app.example' },
    }),
  );
  assert.equal(preflight.status, 204);
  assert.equal(preflight.headers.get('access-control-allow-origin'), 'https://app.example');

  const wrongMethod = await describeHandler(new Request('https://proxy.vercel.app/api/describe'));
  assert.equal(wrongMethod.status, 404);

  const unauth = await describeHandler(
    new Request('https://proxy.vercel.app/api/describe', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify(goodBody()),
    }),
  );
  assert.equal(unauth.status, 401);
  assert.equal(calls.length, 0);

  const ok = await describeHandler(
    new Request('https://proxy.vercel.app/api/describe', {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        Authorization: `Bearer ${makeToken()}`,
        Origin: 'https://app.example',
      },
      body: JSON.stringify(goodBody()),
    }),
  );
  assert.equal(ok.status, 200);
  assert.equal(ok.headers.get('access-control-allow-origin'), 'https://app.example');
  const json = await ok.json();
  assert.equal(json.choices[0].message.content, '{"description":"A desk.","items":["desk"]}');
  assert.equal(calls.length, 1);

  const oversized = new Request('https://proxy.vercel.app/api/describe', {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      Authorization: `Bearer ${makeToken()}`,
    },
    body: new Uint8Array(8 * 1024 * 1024 + 1),
  });
  const tooLarge = await describeHandler(oversized);
  assert.equal(tooLarge.status, 413);
});
