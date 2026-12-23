// Sign in with Apple's server API: confirms a sign-in and ends the app's access to it.

export type AppleConfig = {
  teamId: string;
  keyId: string;
  clientId: string;
  /** PKCS#8 PEM, as downloaded from Apple. */
  privateKey: string;
};

export type AppleGrant = { subject: string; refreshToken: string };

const ORIGIN = "https://appleid.apple.com";
const TIMEOUT_MS = 10_000;

function base64url(bytes: Uint8Array): string {
  return btoa(String.fromCharCode(...bytes))
    .replaceAll("+", "-").replaceAll("/", "_").replaceAll("=", "");
}

/** The short-lived ES256 token Apple expects as the client secret. */
export async function clientSecret(config: AppleConfig, now = Date.now()): Promise<string> {
  const der = Uint8Array.from(
    atob(config.privateKey.replace(/-----[^-]+-----|\s/g, "")),
    (character) => character.charCodeAt(0),
  );
  const algorithm = { name: "ECDSA", namedCurve: "P-256" };
  const key = await crypto.subtle.importKey("pkcs8", der, algorithm, false, ["sign"]);
  const issuedAt = Math.floor(now / 1000);
  const encode = (value: unknown) => base64url(new TextEncoder().encode(JSON.stringify(value)));
  const unsigned = [
    encode({ alg: "ES256", kid: config.keyId }),
    encode({
      iss: config.teamId,
      iat: issuedAt,
      exp: issuedAt + 300,
      aud: ORIGIN,
      sub: config.clientId,
    }),
  ].join(".");
  const signature = await crypto.subtle.sign(
    { name: "ECDSA", hash: "SHA-256" },
    key,
    new TextEncoder().encode(unsigned),
  );
  return `${unsigned}.${base64url(new Uint8Array(signature))}`;
}

async function post(
  config: AppleConfig,
  path: string,
  fields: Record<string, string>,
  request: typeof fetch,
): Promise<Response> {
  return await request(ORIGIN + path, {
    method: "POST",
    body: new URLSearchParams({
      client_id: config.clientId,
      client_secret: await clientSecret(config),
      ...fields,
    }),
    signal: AbortSignal.timeout(TIMEOUT_MS),
  });
}

/** Redeems a fresh authorization code. Null when Apple does not accept it. */
export async function redeem(
  config: AppleConfig,
  code: string,
  request: typeof fetch = fetch,
): Promise<AppleGrant | null> {
  const response = await post(
    config,
    "/auth/token",
    { grant_type: "authorization_code", code },
    request,
  );
  if (!response.ok) return null;
  const { id_token, refresh_token } = await response.json();
  if (typeof id_token !== "string" || typeof refresh_token !== "string") return null;
  // Received directly from Apple over TLS, so the payload is read without checking its signature.
  const payload = id_token.split(".")[1].replaceAll("-", "+").replaceAll("_", "/");
  const { sub } = JSON.parse(atob(payload));
  return typeof sub === "string" ? { subject: sub, refreshToken: refresh_token } : null;
}

/** Apple answers 200 even for unknown tokens: success here only means the request arrived. */
export async function revoke(
  config: AppleConfig,
  refreshToken: string,
  request: typeof fetch = fetch,
): Promise<void> {
  const response = await post(
    config,
    "/auth/revoke",
    { token: refreshToken, token_type_hint: "refresh_token" },
    request,
  );
  await response.body?.cancel();
  if (!response.ok) throw new Error(`Apple revoke answered ${response.status}`);
}
