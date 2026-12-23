import { createPublicKey, verify } from 'node:crypto';

export const GOOGLE_CERTS_URL =
  'https://www.googleapis.com/robot/v1/metadata/x509/securetoken@system.gserviceaccount.com';

function b64urlToBuffer(value) {
  return Buffer.from(value.replace(/-/g, '+').replace(/_/g, '/'), 'base64');
}

function parseJson(buffer) {
  return JSON.parse(buffer.toString('utf8'));
}

/**
 * Fetches and caches Google's public signing certificates for Firebase ID
 * tokens. Honors Cache-Control max-age.
 */
export function createCertProvider(fetchImpl = fetch, now = () => Date.now()) {
  let certs = null;
  let expiresAt = 0;
  return async function getCerts() {
    if (certs && now() < expiresAt) return certs;
    const response = await fetchImpl(GOOGLE_CERTS_URL);
    if (!response.ok) throw new Error(`cert fetch failed: ${response.status}`);
    certs = await response.json();
    const match = /max-age=(\d+)/.exec(response.headers?.get?.('cache-control') ?? '');
    expiresAt = now() + (match ? Number(match[1]) : 3600) * 1000;
    return certs;
  };
}

/**
 * Verifies a Firebase Auth ID token (RS256) and returns its claims.
 * Throws an Error with a short, non-sensitive message on any failure.
 */
export async function verifyFirebaseIdToken(token, { projectId, getCerts, nowSeconds }) {
  if (!projectId) throw new Error('server auth is not configured');
  const parts = typeof token === 'string' ? token.split('.') : [];
  if (parts.length !== 3) throw new Error('malformed token');

  let header;
  let claims;
  try {
    header = parseJson(b64urlToBuffer(parts[0]));
    claims = parseJson(b64urlToBuffer(parts[1]));
  } catch {
    throw new Error('malformed token');
  }
  if (header.alg !== 'RS256' || typeof header.kid !== 'string') {
    throw new Error('unsupported token algorithm');
  }

  const certs = await getCerts();
  const pem = certs[header.kid];
  if (!pem) throw new Error('unknown signing key');

  const valid = verify(
    'RSA-SHA256',
    Buffer.from(`${parts[0]}.${parts[1]}`),
    createPublicKey(pem),
    b64urlToBuffer(parts[2]),
  );
  if (!valid) throw new Error('bad signature');

  const now = nowSeconds ?? Math.floor(Date.now() / 1000);
  if (claims.aud !== projectId) throw new Error('wrong audience');
  if (claims.iss !== `https://securetoken.google.com/${projectId}`) {
    throw new Error('wrong issuer');
  }
  if (typeof claims.exp !== 'number' || claims.exp <= now) throw new Error('token expired');
  if (typeof claims.iat !== 'number' || claims.iat > now + 300) {
    throw new Error('token issued in the future');
  }
  if (typeof claims.sub !== 'string' || claims.sub.length === 0 || claims.sub.length > 128) {
    throw new Error('missing subject');
  }
  return claims;
}
