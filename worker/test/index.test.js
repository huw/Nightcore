import assert from "node:assert/strict";
import { generateKeyPairSync, verify } from "node:crypto";
import { afterEach, test } from "node:test";
import worker, { parse, payload } from "../src/index.js";

const { privateKey, publicKey } = generateKeyPairSync("ec", { namedCurve: "P-256" });
const token = "ab".repeat(80);
const realFetch = globalThis.fetch;
afterEach(() => {
  globalThis.fetch = realFetch;
});

function setUp({ allowed = true, apple = () => new Response(null, { status: 200 }) } = {}) {
  const calls = [];
  globalThis.fetch = async (url, options) => {
    calls.push({ url, ...options });
    return apple();
  };
  const env = {
    APNS_TEAM_ID: "TEAM",
    APNS_KEY_ID: "KEY",
    APNS_KEY_P8: privateKey.export({ type: "pkcs8", format: "pem" }),
    APNS_TOPIC: "app.push-type.liveactivity",
    PER_DEVICE: { limit: async () => ({ success: allowed }) },
  };
  return { calls, env };
}

function post(body, path = "/break", method = "POST") {
  const init = method === "POST" ? { method, body: JSON.stringify(body) } : { method };
  return new Request(`https://push.example${path}`, init);
}

function aBreak(extra = {}) {
  const now = Date.now() / 1000;
  return { token, startedAt: now, endsAt: now + 30, ...extra };
}

test("starts the activity with a token Apple can check", async () => {
  const { calls, env } = setUp();
  const response = await worker.fetch(post(aBreak()), env);
  assert.equal(response.status, 200);
  assert.equal(calls.length, 1);
  assert.equal(calls[0].url, `https://api.push.apple.com/3/device/${token}`);
  assert.equal(calls[0].headers["apns-push-type"], "liveactivity");
  assert.equal(calls[0].headers["apns-topic"], "app.push-type.liveactivity");

  const [header, claims, signature] = calls[0].headers.authorization.replace("bearer ", "").split(".");
  const read = (part) => JSON.parse(Buffer.from(part, "base64url"));
  assert.deepEqual(read(header), { alg: "ES256", kid: "KEY" });
  assert.equal(read(claims).iss, "TEAM");
  assert.ok(Math.abs(read(claims).iat - Date.now() / 1000) < 5);
  const key = { key: publicKey, dsaEncoding: "ieee-p1363" };
  assert.ok(verify("sha256", Buffer.from(`${header}.${claims}`), key, Buffer.from(signature, "base64url")));
});

test("reuses the signed token", async () => {
  const { calls, env } = setUp();
  await worker.fetch(post(aBreak()), env);
  await worker.fetch(post(aBreak()), env);
  assert.equal(calls[0].headers.authorization, calls[1].headers.authorization);
});

test("gives dates the way Swift reads them", () => {
  // 2001-01-01 plus 100 s and 130 s.
  const { aps } = payload({ startedAt: 978307300, endsAt: 978307330 }, 978307300.7);
  assert.deepEqual(aps["content-state"], { startedAt: 100, endsAt: 130 });
  assert.equal(aps["stale-date"], 978307330);
  assert.equal(aps.timestamp, 978307300);
  assert.equal(aps.event, "start");
  assert.equal(aps["attributes-type"], "BreakActivityAttributes");
  assert.ok(aps.alert.title);
});

test("turns down anything that isn't a break under way", () => {
  const now = 1000;
  const good = { token, startedAt: 990, endsAt: 1020 };
  assert.ok(parse(JSON.stringify(good), now));
  for (const bad of [
    { ...good, token: "../../evil" },
    { ...good, token: "ab" },
    { ...good, token: undefined },
    { ...good, endsAt: 999 },
    { ...good, endsAt: 1000 + 3600 },
    { ...good, startedAt: 1030 },
    { ...good, startedAt: -100000 },
    { ...good, endsAt: "1020" },
    null,
    [],
  ]) {
    assert.equal(parse(JSON.stringify(bad), now), null, JSON.stringify(bad));
  }
  assert.equal(parse("{", now), null);
});

test("never calls Apple for a bad or a repeated request", async () => {
  const { calls, env } = setUp();
  assert.equal((await worker.fetch(post({}), env)).status, 400);
  assert.equal((await worker.fetch(post(aBreak({ padding: "x".repeat(3000) })), env)).status, 400);
  assert.equal((await worker.fetch(post(aBreak(), "/"), env)).status, 404);
  assert.equal((await worker.fetch(post(null, "/break", "GET"), env)).status, 405);
  const limited = setUp({ allowed: false });
  assert.equal((await worker.fetch(post(aBreak()), limited.env)).status, 429);
  assert.equal(calls.length + limited.calls.length, 0);
});

test("says when the signing key is wrong", async () => {
  const { calls, env } = setUp();
  const response = await worker.fetch(post(aBreak()), { ...env, APNS_KEY_ID: "OTHER", APNS_KEY_P8: "nonsense" });
  assert.equal(response.status, 500);
  assert.equal(calls.length, 0);
});

test("passes on Apple's reason", async () => {
  const gone = setUp({ apple: () => Response.json({ reason: "Unregistered" }, { status: 410 }) });
  const response = await worker.fetch(post(aBreak()), gone.env);
  assert.equal(response.status, 410);
  assert.deepEqual(await response.json(), { result: "Unregistered" });
  const bad = setUp({ apple: () => Response.json({ reason: "BadDeviceToken" }, { status: 400 }) });
  assert.equal((await worker.fetch(post(aBreak()), bad.env)).status, 502);
  const down = setUp({ apple: () => { throw new Error("down"); } });
  assert.equal((await worker.fetch(post(aBreak()), down.env)).status, 502);
});
