import assert from "node:assert/strict";
import { generateKeyPairSync, verify } from "node:crypto";
import { test } from "node:test";
import { type AppleConfig, clientSecret, redeem, revoke } from "./apple.ts";
import { deleteAccount, type Dependencies } from "./handler.ts";

const keys = generateKeyPairSync("ec", { namedCurve: "P-256" });
const config: AppleConfig = {
  teamId: "TEAM",
  keyId: "KEY",
  clientId: "com.example.app",
  privateKey: keys.privateKey.export({ type: "pkcs8", format: "pem" }).toString(),
};

function setup(overrides: Partial<Dependencies> = {}) {
  const calls: string[] = [];
  const dependencies: Dependencies = {
    appleSubjects: async () => ["apple-user"],
    redeemAppleCode: async (code) => {
      calls.push(`redeem ${code}`);
      return { subject: "apple-user", refreshToken: "refresh" };
    },
    revokeApple: async (token) => void calls.push(`revoke ${token}`),
    deleteUser: async (id) => {
      calls.push(`delete ${id}`);
      return "deleted";
    },
    log: () => void calls.push("log"),
    ...overrides,
  };
  return { calls, dependencies };
}

test("an email user is deleted without Apple", async () => {
  const { calls, dependencies } = setup({ appleSubjects: async () => [] });
  const response = await deleteAccount("u1", undefined, dependencies);
  assert.equal(response.status, 200);
  assert.deepEqual(calls, ["delete u1"]);
});

test("an Apple user is confirmed, deleted, then revoked", async () => {
  const { calls, dependencies } = setup();
  const response = await deleteAccount("u1", "code", dependencies);
  assert.equal(response.status, 200);
  assert.deepEqual(calls, ["redeem code", "delete u1", "revoke refresh"]);
});

for (const code of [undefined, "", 5]) {
  test(`an Apple user without a code (${code}) is asked for one`, async () => {
    const { calls, dependencies } = setup();
    const response = await deleteAccount("u1", code, dependencies);
    assert.equal(response.status, 409);
    assert.deepEqual(await response.json(), { error: "apple_confirmation_required" });
    assert.deepEqual(calls, []);
  });
}

for (const grant of [null, { subject: "somebody-else", refreshToken: "refresh" }]) {
  test(`a code Apple refuses or from another account deletes nothing (${grant?.subject})`, async () => {
    const { calls, dependencies } = setup({ redeemAppleCode: async () => grant });
    const response = await deleteAccount("u1", "code", dependencies);
    assert.deepEqual(await response.json(), { error: "apple_confirmation_failed" });
    assert.deepEqual(calls, []);
  });
}

test("a refused deletion keeps Apple access", async () => {
  const { calls, dependencies } = setup({ deleteUser: async () => "ownerMustTransfer" });
  const response = await deleteAccount("u1", "code", dependencies);
  assert.equal(response.status, 409);
  assert.deepEqual(await response.json(), { error: "owner_must_transfer" });
  assert.deepEqual(calls, ["redeem code"]);
});

test("a failed revocation is retried and logged, and the deletion still succeeds", async () => {
  const { calls, dependencies } = setup({
    revokeApple: async () => {
      throw new Error("down");
    },
  });
  const response = await deleteAccount("u1", "code", dependencies);
  assert.equal(response.status, 200);
  assert.deepEqual(calls, ["redeem code", "delete u1", "log", "log", "log"]);
});

test("the client secret is a valid ES256 token for Apple", async () => {
  const [header, payload, signature] = (await clientSecret(config, 1_800_000_000_000)).split(".");
  const decode = (part: string) => JSON.parse(Buffer.from(part, "base64url").toString());
  assert.deepEqual(decode(header), { alg: "ES256", kid: "KEY" });
  assert.deepEqual(decode(payload), {
    iss: "TEAM",
    iat: 1_800_000_000,
    exp: 1_800_000_300,
    aud: "https://appleid.apple.com",
    sub: "com.example.app",
  });
  assert.ok(verify(
    "sha256",
    Buffer.from(`${header}.${payload}`),
    { key: keys.publicKey, dsaEncoding: "ieee-p1363" },
    Buffer.from(signature, "base64url"),
  ));
});

test("redeeming returns Apple's user and token", async () => {
  const claims = Buffer.from(JSON.stringify({ sub: "çiğdem>>>???" })).toString("base64url");
  let sent = new URLSearchParams();
  const grant = await redeem(config, "code", async (url, init) => {
    assert.equal(url, "https://appleid.apple.com/auth/token");
    sent = init?.body as URLSearchParams;
    return Response.json({ id_token: `h.${claims}.s`, refresh_token: "refresh" });
  });
  assert.equal(grant?.refreshToken, "refresh");
  assert.equal(sent.get("grant_type"), "authorization_code");
  assert.equal(sent.get("code"), "code");
});

test("a code Apple rejects redeems to nothing", async () => {
  const rejected = async () => Response.json({ error: "invalid_grant" }, { status: 400 });
  assert.equal(await redeem(config, "code", rejected), null);
});

test("a server error while revoking is reported", async () => {
  await assert.rejects(revoke(config, "refresh", async () => new Response(null, { status: 503 })));
});
