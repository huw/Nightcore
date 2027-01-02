/**
 * Starts Nightcore's Live Activity when a break begins on a shield, where iOS may not let us start one.
 *
 * It keeps nothing. Knowing a device's push token is what allows a request, and all a request can do is
 * show that device a break countdown.
 */

const APNS = "https://api.push.apple.com/3/device/";
/** Swift counts seconds from 2001 when it decodes a Date. */
const SWIFT_EPOCH = 978307200;
const MAX_BREAK = 15 * 60;

export default {
  async fetch(request, env) {
    if (new URL(request.url).pathname !== "/break") {
      return answer(404, "not found");
    }
    if (request.method !== "POST") {
      return answer(405, "use POST");
    }
    const text = await request.text();
    const now = Date.now() / 1000;
    const asked = text.length > 2000 ? null : parse(text, now);
    if (!asked) {
      return answer(400, "bad request");
    }
    const { success } = await env.PER_DEVICE.limit({ key: asked.token });
    if (!success) {
      return answer(429, "too many requests");
    }

    let authorization;
    try {
      authorization = `bearer ${await providerToken(env, now)}`;
    } catch {
      return answer(500, "the signing key is missing or wrong");
    }

    let response;
    try {
      response = await fetch(APNS + asked.token, {
        method: "POST",
        headers: {
          authorization,
          "apns-push-type": "liveactivity",
          "apns-topic": env.APNS_TOPIC,
          "apns-priority": "10",
          // Useless once the break is over.
          "apns-expiration": String(Math.floor(asked.endsAt)),
        },
        body: JSON.stringify(payload(asked, now)),
      });
    } catch {
      return answer(502, "could not reach Apple");
    }
    if (response.ok) {
      return answer(200, "sent");
    }
    const { reason = "unknown" } = await response.json().catch(() => ({}));
    return answer(response.status === 410 ? 410 : 502, reason);
  },
};

/** Null unless it is a break that is under way. Times are seconds since 1970. */
export function parse(text, now) {
  let body;
  try {
    body = JSON.parse(text);
  } catch {
    return null;
  }
  const { token, startedAt, endsAt } = body ?? {};
  const isValid =
    typeof token === "string" &&
    /^[0-9a-f]{64,512}$/.test(token) &&
    Number.isFinite(startedAt) &&
    Number.isFinite(endsAt) &&
    endsAt > now &&
    startedAt < endsAt &&
    endsAt - startedAt <= MAX_BREAK &&
    endsAt - now <= MAX_BREAK;
  return isValid ? { token, startedAt, endsAt } : null;
}

/** The names have to match BreakActivityAttributes in the app. */
export function payload({ startedAt, endsAt }, now) {
  return {
    aps: {
      timestamp: Math.floor(now),
      event: "start",
      "attributes-type": "BreakActivityAttributes",
      attributes: {},
      "content-state": {
        startedAt: startedAt - SWIFT_EPOCH,
        endsAt: endsAt - SWIFT_EPOCH,
      },
      "stale-date": Math.floor(endsAt),
      // Apple requires an alert to start one.
      alert: { title: "Eye break", body: "Look at something far away." },
    },
  };
}

let cached;

/** Apple wants the same token used for 20 to 60 minutes. */
async function providerToken(env, now) {
  if (cached && cached.key === env.APNS_KEY_ID && now - cached.issuedAt < 40 * 60) {
    return cached.token;
  }
  const issuedAt = Math.floor(now);
  const token = await sign({ alg: "ES256", kid: env.APNS_KEY_ID }, { iss: env.APNS_TEAM_ID, iat: issuedAt }, env.APNS_KEY_P8);
  cached = { key: env.APNS_KEY_ID, issuedAt, token };
  return token;
}

async function sign(header, claims, pem) {
  const der = Uint8Array.from(atob(pem.replace(/-----[^-]+-----|\s/g, "")), (c) => c.charCodeAt(0));
  const algorithm = { name: "ECDSA", namedCurve: "P-256" };
  const key = await crypto.subtle.importKey("pkcs8", der, algorithm, false, ["sign"]);
  const encode = (value) => base64url(new TextEncoder().encode(JSON.stringify(value)));
  const unsigned = `${encode(header)}.${encode(claims)}`;
  const signature = await crypto.subtle.sign(
    { name: "ECDSA", hash: "SHA-256" },
    key,
    new TextEncoder().encode(unsigned),
  );
  return `${unsigned}.${base64url(new Uint8Array(signature))}`;
}

function base64url(bytes) {
  return btoa(String.fromCharCode(...bytes)).replaceAll("+", "-").replaceAll("/", "_").replaceAll("=", "");
}

function answer(status, result) {
  return Response.json({ result }, { status });
}
