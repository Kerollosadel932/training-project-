import test from 'node:test';
import assert from 'node:assert/strict';
import { createServer } from 'node:http';
import { generateKeyPairSync, sign } from 'node:crypto';
import { createHandler, validateBody, loadConfig } from '../server.mjs';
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
const goodBody = () => ({
  model: 'client-chosen-model',
  messages: [
    {
      role: 'user',
      content: [
        { type: 'text', text: 'Describe this scene' },
        { type: 'image_url', image_url: { url: PNG_URL } },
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
    upstreamKey: 'server-secret',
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
  new Response(JSON.stringify({ choices: [{ message: { content: '{"description":"A desk.","items":["desk"]}' } }] }), {
    status: 200,
  });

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

test('forwards a valid request with the server key and a server-chosen model', async () => {
  await withProxy({ model: 'server-model' }, okUpstream, async (base, calls) => {
    const res = await post(base, goodBody(), makeToken());
    assert.equal(res.status, 200);
    const json = await res.json();
    assert.equal(json.choices[0].message.content.includes('A desk.'), true);
    assert.equal(calls.length, 1);
    assert.equal(calls[0].init.headers.Authorization, 'Bearer server-secret');
    assert.equal(JSON.parse(calls[0].init.body).model, 'server-model');
  });
});

test('rejects requests without a valid Firebase token', async () => {
  await withProxy({}, okUpstream, async (base, calls) => {
    assert.equal((await post(base, goodBody())).status, 401);
    assert.equal((await post(base, goodBody(), 'garbage')).status, 401);
    assert.equal(calls.length, 0);
  });
});

test('returns 503 when the provider key is not configured', async () => {
  await withProxy({ upstreamKey: '' }, okUpstream, async (base) => {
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

test('maps provider failures without leaking provider bodies', async () => {
  const cases = [
    [async () => new Response('secret provider detail', { status: 500 }), 502],
    [async () => new Response('busy', { status: 429 }), 429],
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
  const config = { ...loadConfig({}), upstreamKey: 'k', firebaseProjectId: PROJECT, requireAuth: false, maxTrackedKeys: 2 };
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
