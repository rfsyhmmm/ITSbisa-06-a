// Run: deno test --allow-env --allow-read supabase/functions/payment_test.ts
// All HTTP is mocked; --allow-net is deliberately omitted.
import {
  DEFAULT_MIDTRANS_FINISH_URL,
  isAllowedFinishUrl,
  midtransFinishUrl,
} from "./_shared/env.ts";
const handlers: ((req: Request) => Promise<Response>)[] = [];
const originalServe = Deno.serve;
Deno.serve = ((handler: (req: Request) => Promise<Response>) => {
  handlers.push(handler);
  return {};
}) as typeof Deno.serve;
await import("./create-donation/index.ts");
await import("./midtrans-notification/index.ts");
await import("./cancel-donation/index.ts");
await import("./sync-donation-status/index.ts");
Deno.serve = originalServe;

Deno.env.set("SUPABASE_URL", "https://unit-test.invalid");
Deno.env.set("ITSBISA_PUBLISHABLE_KEY", "sb_publishable_test");
Deno.env.set("ITSBISA_SECRET_KEY", "sb_secret_test");
Deno.env.set("MIDTRANS_SERVER_KEY", "SB-Mid-server-test");
const campaign = "00000000-0000-4000-8000-000000000001";
const donorId = "00000000-0000-4000-8000-000000000002";
const ownerId = "00000000-0000-4000-8000-000000000003";
const outsiderId = "00000000-0000-4000-8000-000000000004";
const donationId = "00000000-0000-4000-8000-000000000010";
const valid = { campaign_id: campaign, request_id: campaign, amount: 5000, is_anonymous: false };
const originalFetch = globalThis.fetch;
function assert(value: unknown, message: string) { if (!value) throw new Error(message); }
function response(value: unknown, status = 200) {
  return new Response(JSON.stringify(value), { status, headers: { "Content-Type": "application/json" } });
}
function request(body: unknown, auth = true, fn = "create-donation") {
  return new Request(`https://unit-test.invalid/functions/v1/${fn}`, {
    method: "POST", headers: { "Content-Type": "application/json", ...(auth ? { Authorization: "Bearer user-session" } : {}) },
    body: JSON.stringify(body),
  });
}

for (const mode of ["normal", "retry", "claimed", "timeout", "save-error", "invalid", "no-auth"] as const) {
  Deno.test(`checkout: ${mode}`, async () => {
    const calls: { url: string; method: string; body: string }[] = [];
    globalThis.fetch = ((input: string | URL | Request, init?: RequestInit) => {
      const url = input instanceof Request ? input.url : String(input);
      const method = init?.method ?? (input instanceof Request ? input.method : "GET");
      calls.push({ url, method, body: String(init?.body ?? "") });
      if (url.endsWith("/auth/v1/user")) return Promise.resolve(response({ id: campaign, email: "test@student.its.ac.id" }));
      if (url.includes("/rpc/create_money_donation")) return Promise.resolve(response([{ donation_id: campaign, order_id: "ITSB-test", gross_amount: 5000 }]));
      if (url.includes("/rpc/claim_money_checkout")) return Promise.resolve(response(mode !== "claimed"));
      if (url.includes("/payment_transactions") && method === "GET") return Promise.resolve(response({ status: "pending", redirect_url: mode === "retry" ? "https://app.sandbox.midtrans.com/snap/test" : null }));
      if (url.includes("/v2/ITSB-test/status")) return Promise.resolve(response({ status_code: "404" }, 404));
      if (url.includes("/snap/v1/transactions")) {
        if (mode === "timeout") return Promise.reject(new Error("simulated timeout"));
        return Promise.resolve(response({ token: "snap-test", redirect_url: "https://app.sandbox.midtrans.com/snap/test" }));
      }
      if (url.includes("/payment_transactions") && method === "PATCH") {
        if (mode === "save-error") return Promise.resolve(response({ message: "simulated save error" }, 500));
        return Promise.resolve(new Response(null, { status: 204 }));
      }
      return Promise.reject(new Error(`Unexpected HTTP: ${method} ${url}`));
    }) as typeof fetch;
    try {
      const result = await handlers[0](request(mode === "invalid" ? { ...valid, amount: 4999 } : valid, mode !== "no-auth"));
      const expected = mode === "no-auth" ? 401 : mode === "invalid" ? 400 : mode === "claimed" ? 409 : ["timeout", "save-error"].includes(mode) ? 502 : 200;
      assert(result.status === expected, `Expected ${expected}, got ${result.status}: ${await result.text()}`);
      const snaps = calls.filter(call => call.url.includes("/snap/v1/transactions"));
      if (["retry", "claimed", "invalid", "no-auth"].includes(mode)) assert(snaps.length === 0, "Must not create another Snap order");
      if (mode === "timeout") assert(!calls.some(call => call.method === "PATCH"), "Ambiguous timeout must not change payment status");
      assert(!calls.some(call => call.body.includes('"status":"failed"') || call.body.includes('"status":"failure"')), "Do not mark ambiguous failures final");
    } finally { globalThis.fetch = originalFetch; }
  });
}

Deno.test("webhook: invalid signature performs no database or Midtrans HTTP", async () => {
  globalThis.fetch = (() => { throw new Error("Unexpected HTTP for invalid signature"); }) as typeof fetch;
  try {
    const result = await handlers[1](request({ order_id: "ITSB-test", status_code: "200", gross_amount: "5000.00", signature_key: "invalid" }, false));
    assert(result.status === 403, "Invalid signatures must be rejected");
  } finally { globalThis.fetch = originalFetch; }
});

Deno.test("webhook: unrelated test order is acknowledged without external HTTP", async () => {
  globalThis.fetch = (() => { throw new Error("Unexpected HTTP for unrelated order"); }) as typeof fetch;
  try {
    const result = await handlers[1](request({ order_id: "payment_notif_test_example", status_code: "200", gross_amount: "10000.00", signature_key: "dummy-test-signature" }, false));
    assert(result.status === 200, "Unrelated orders must be acknowledged");
    assert((await result.json()).result === "ignored", "Unrelated orders must be ignored");
  } finally { globalThis.fetch = originalFetch; }
});

Deno.test("cancel-donation: unauthenticated returns 401", async () => {
  globalThis.fetch = (() => { throw new Error("Unexpected HTTP for unauthenticated cancel"); }) as typeof fetch;
  try {
    const result = await handlers[2](request({ donation_id: donationId }, false, "cancel-donation"));
    assert(result.status === 401, `Expected 401, got ${result.status}`);
  } finally { globalThis.fetch = originalFetch; }
});

Deno.test("cancel-donation: invalid payload returns 400", async () => {
  const calls: { url: string; method: string; body: string }[] = [];
  globalThis.fetch = ((input: string | URL | Request, init?: RequestInit) => {
    const url = input instanceof Request ? input.url : String(input);
    const method = init?.method ?? (input instanceof Request ? input.method : "GET");
    calls.push({ url, method, body: String(init?.body ?? "") });
    if (url.endsWith("/auth/v1/user")) return Promise.resolve(response({ id: donorId, email: "donor@student.its.ac.id" }));
    return Promise.reject(new Error(`Unexpected HTTP: ${method} ${url}`));
  }) as typeof fetch;
  try {
    const result = await handlers[2](request({ donation_id: "not-a-uuid" }, true, "cancel-donation"));
    assert(result.status === 400, `Expected 400, got ${result.status}`);
    assert(!calls.some((call) => call.url.includes("/rest/v1/") || call.url.includes("midtrans.com")), "Invalid payload must not query DB or Midtrans");
  } finally { globalThis.fetch = originalFetch; }
});

Deno.test("cancel-donation: single pending abandoned before Midtrans (404) cancels locally", async () => {
  const calls: { url: string; method: string; body: string }[] = [];
  globalThis.fetch = ((input: string | URL | Request, init?: RequestInit) => {
    const url = input instanceof Request ? input.url : String(input);
    const method = init?.method ?? (input instanceof Request ? input.method : "GET");
    calls.push({ url, method, body: String(init?.body ?? "") });
    if (url.endsWith("/auth/v1/user")) return Promise.resolve(response({ id: donorId, email: "donor@student.its.ac.id" }));
    if (url.includes("/rest/v1/donations") && method === "GET") {
      return Promise.resolve(response({
        id: donationId,
        donor_id: donorId,
        status: "pending",
        campaign_id: campaign,
        payment_transactions: [{ order_id: "ITSB-test" }],
      }));
    }
    if (url.includes("/v2/ITSB-test/status")) return Promise.resolve(response({ status_code: "404" }, 404));
    if (url.includes("/rpc/cancel_pending_donation_local") && method === "POST") return Promise.resolve(response("cancel"));
    return Promise.reject(new Error(`Unexpected HTTP: ${method} ${url}`));
  }) as typeof fetch;
  try {
    const result = await handlers[2](request({ donation_id: donationId }, true, "cancel-donation"));
    assert(result.status === 200, `Expected 200, got ${result.status}`);
    const payload = await result.json();
    assert(payload.result === "cancel", `Expected result "cancel", got ${payload.result}`);
    assert(calls.some((call) => call.method === "POST" && call.url.includes("/rpc/cancel_pending_donation_local")), "Must call /rpc/cancel_pending_donation_local");
    assert(!calls.some((call) => call.url.includes("/v2/ITSB-test/cancel")), "Must not call Midtrans cancel on 404");
  } finally { globalThis.fetch = originalFetch; }
});

Deno.test("cancel-donation: single pending on Midtrans cancels via Midtrans then reconciles", async () => {
  const calls: { url: string; method: string; body: string }[] = [];
  let cancelledOnMidtrans = false;
  globalThis.fetch = ((input: string | URL | Request, init?: RequestInit) => {
    const url = input instanceof Request ? input.url : String(input);
    const method = init?.method ?? (input instanceof Request ? input.method : "GET");
    calls.push({ url, method, body: String(init?.body ?? "") });
    if (url.endsWith("/auth/v1/user")) return Promise.resolve(response({ id: donorId, email: "donor@student.its.ac.id" }));
    if (url.includes("/rest/v1/donations") && method === "GET") {
      return Promise.resolve(response({
        id: donationId,
        donor_id: donorId,
        status: "pending",
        campaign_id: campaign,
        payment_transactions: [{ order_id: "ITSB-test" }],
      }));
    }
    if (url.includes("/v2/ITSB-test/status")) {
      return Promise.resolve(response({
        status_code: cancelledOnMidtrans ? "200" : "201",
        transaction_status: cancelledOnMidtrans ? "cancel" : "pending",
        order_id: "ITSB-test",
        gross_amount: "5000.00",
      }));
    }
    if (url.includes("/v2/ITSB-test/cancel") && method === "POST") {
      cancelledOnMidtrans = true;
      return Promise.resolve(response({ status_code: "200", transaction_status: "cancel", order_id: "ITSB-test" }));
    }
    if (url.includes("/rpc/apply_payment_notification") && method === "POST") return Promise.resolve(response("cancel"));
    return Promise.reject(new Error(`Unexpected HTTP: ${method} ${url}`));
  }) as typeof fetch;
  try {
    const result = await handlers[2](request({ donation_id: donationId }, true, "cancel-donation"));
    assert(result.status === 200, `Expected 200, got ${result.status}`);
    const payload = await result.json();
    assert(payload.result === "cancel", `Expected result "cancel", got ${payload.result}`);
    assert(calls.some((call) => call.method === "POST" && call.url.includes("/v2/ITSB-test/cancel")), "Must POST /v2/ITSB-test/cancel");
    assert(calls.some((call) => call.method === "POST" && call.url.includes("/rpc/apply_payment_notification")), "Must reconcile via /rpc/apply_payment_notification");
  } finally { globalThis.fetch = originalFetch; }
});

Deno.test("cancel-donation: single donation already settled on Midtrans reconciles without cancelling", async () => {
  const calls: { url: string; method: string; body: string }[] = [];
  globalThis.fetch = ((input: string | URL | Request, init?: RequestInit) => {
    const url = input instanceof Request ? input.url : String(input);
    const method = init?.method ?? (input instanceof Request ? input.method : "GET");
    calls.push({ url, method, body: String(init?.body ?? "") });
    if (url.endsWith("/auth/v1/user")) return Promise.resolve(response({ id: donorId, email: "donor@student.its.ac.id" }));
    if (url.includes("/rest/v1/donations") && method === "GET") {
      return Promise.resolve(response({
        id: donationId,
        donor_id: donorId,
        status: "pending",
        campaign_id: campaign,
        payment_transactions: [{ order_id: "ITSB-test" }],
      }));
    }
    if (url.includes("/v2/ITSB-test/status")) {
      return Promise.resolve(response({
        status_code: "200",
        transaction_status: "settlement",
        order_id: "ITSB-test",
        gross_amount: "5000.00",
      }));
    }
    if (url.includes("/rpc/apply_payment_notification") && method === "POST") return Promise.resolve(response("settlement"));
    return Promise.reject(new Error(`Unexpected HTTP: ${method} ${url}`));
  }) as typeof fetch;
  try {
    const result = await handlers[2](request({ donation_id: donationId }, true, "cancel-donation"));
    assert(result.status === 200, `Expected 200, got ${result.status}`);
    const payload = await result.json();
    assert(payload.result === "settlement", `Expected result "settlement", got ${payload.result}`);
    assert(!calls.some((call) => call.method === "POST" && call.url.includes("/cancel")), "Must not POST to Midtrans /cancel when already settled");
    assert(calls.some((call) => call.method === "POST" && call.url.includes("/rpc/apply_payment_notification") && call.body.includes('"transaction_status":"settlement"')), "Must apply settlement notification");
  } finally { globalThis.fetch = originalFetch; }
});

Deno.test("cancel-donation: non-pending donation returns 409", async () => {
  const calls: { url: string; method: string; body: string }[] = [];
  globalThis.fetch = ((input: string | URL | Request, init?: RequestInit) => {
    const url = input instanceof Request ? input.url : String(input);
    const method = init?.method ?? (input instanceof Request ? input.method : "GET");
    calls.push({ url, method, body: String(init?.body ?? "") });
    if (url.endsWith("/auth/v1/user")) return Promise.resolve(response({ id: donorId, email: "donor@student.its.ac.id" }));
    if (url.includes("/rest/v1/donations") && method === "GET") {
      return Promise.resolve(response({
        id: donationId,
        donor_id: donorId,
        status: "paid",
        campaign_id: campaign,
        payment_transactions: [{ order_id: "ITSB-test" }],
      }));
    }
    return Promise.reject(new Error(`Unexpected HTTP: ${method} ${url}`));
  }) as typeof fetch;
  try {
    const result = await handlers[2](request({ donation_id: donationId }, true, "cancel-donation"));
    assert(result.status === 409, `Expected 409, got ${result.status}`);
    assert(!calls.some((call) => call.url.includes("midtrans.com") || call.url.includes("/rpc/")), "Must not call Midtrans or RPC for non-pending donation");
  } finally { globalThis.fetch = originalFetch; }
});

Deno.test("cancel-donation: bulk cancel on completed campaign by owner cancels pending and reports counts", async () => {
  const calls: { url: string; method: string; body: string }[] = [];
  globalThis.fetch = ((input: string | URL | Request, init?: RequestInit) => {
    const url = input instanceof Request ? input.url : String(input);
    const method = init?.method ?? (input instanceof Request ? input.method : "GET");
    calls.push({ url, method, body: String(init?.body ?? "") });
    if (url.endsWith("/auth/v1/user")) return Promise.resolve(response({ id: ownerId, email: "owner@student.its.ac.id" }));
    if (url.includes("/rest/v1/campaigns") && method === "GET") {
      return Promise.resolve(response({
        id: campaign,
        owner_id: ownerId,
        status: "completed",
        deadline: "2026-01-01T00:00:00.000Z",
      }));
    }
    if (url.includes("/rest/v1/profiles") && method === "GET") return Promise.resolve(response({ role: "user" }));
    if (url.includes("/rest/v1/donations") && method === "GET") {
      return Promise.resolve(response([
        { id: donationId, payment_transactions: [{ order_id: "ITSB-bulk-cancel" }] },
        { id: "00000000-0000-4000-8000-000000000011", payment_transactions: [{ order_id: "ITSB-bulk-settled" }] },
      ]));
    }
    if (url.includes("/v2/ITSB-bulk-cancel/status")) return Promise.resolve(response({ status_code: "404" }, 404));
    if (url.includes("/rpc/cancel_pending_donation_local") && method === "POST") return Promise.resolve(response("cancel"));
    if (url.includes("/v2/ITSB-bulk-settled/status")) {
      return Promise.resolve(response({
        status_code: "200",
        transaction_status: "settlement",
        order_id: "ITSB-bulk-settled",
        gross_amount: "5000.00",
      }));
    }
    if (url.includes("/rpc/apply_payment_notification") && method === "POST") return Promise.resolve(response("settlement"));
    return Promise.reject(new Error(`Unexpected HTTP: ${method} ${url}`));
  }) as typeof fetch;
  try {
    const result = await handlers[2](request({ campaign_id: campaign }, true, "cancel-donation"));
    assert(result.status === 200, `Expected 200, got ${result.status}`);
    const payload = await result.json();
    assert(payload.processed === 2, `Expected processed=2, got ${payload.processed}`);
    assert(payload.cancelled === 1, `Expected cancelled=1, got ${payload.cancelled}`);
    assert(payload.settled === 1, `Expected settled=1, got ${payload.settled}`);
    assert(calls.some((call) => call.method === "POST" && call.url.includes("/rpc/cancel_pending_donation_local")), "Must cancel abandoned pending order locally");
    assert(calls.some((call) => call.method === "POST" && call.url.includes("/rpc/apply_payment_notification")), "Must reconcile settled order");
  } finally { globalThis.fetch = originalFetch; }
});

Deno.test("cancel-donation: bulk cancel on active non-expired campaign returns 400", async () => {
  const calls: { url: string; method: string; body: string }[] = [];
  globalThis.fetch = ((input: string | URL | Request, init?: RequestInit) => {
    const url = input instanceof Request ? input.url : String(input);
    const method = init?.method ?? (input instanceof Request ? input.method : "GET");
    calls.push({ url, method, body: String(init?.body ?? "") });
    if (url.endsWith("/auth/v1/user")) return Promise.resolve(response({ id: ownerId, email: "owner@student.its.ac.id" }));
    if (url.includes("/rest/v1/campaigns") && method === "GET") {
      return Promise.resolve(response({
        id: campaign,
        owner_id: ownerId,
        status: "active",
        deadline: new Date(Date.now() + 86400000).toISOString(),
      }));
    }
    if (url.includes("/rest/v1/profiles") && method === "GET") return Promise.resolve(response({ role: "user" }));
    return Promise.reject(new Error(`Unexpected HTTP: ${method} ${url}`));
  }) as typeof fetch;
  try {
    const result = await handlers[2](request({ campaign_id: campaign }, true, "cancel-donation"));
    assert(result.status === 400, `Expected 400, got ${result.status}`);
    assert(!calls.some((call) => call.url.includes("/rest/v1/donations") || call.url.includes("midtrans.com")), "Must not process donations for active non-expired campaign");
  } finally { globalThis.fetch = originalFetch; }
});

Deno.test("cancel-donation: bulk cancel by non-owner non-admin returns 403", async () => {
  const calls: { url: string; method: string; body: string }[] = [];
  globalThis.fetch = ((input: string | URL | Request, init?: RequestInit) => {
    const url = input instanceof Request ? input.url : String(input);
    const method = init?.method ?? (input instanceof Request ? input.method : "GET");
    calls.push({ url, method, body: String(init?.body ?? "") });
    if (url.endsWith("/auth/v1/user")) return Promise.resolve(response({ id: outsiderId, email: "outsider@student.its.ac.id" }));
    if (url.includes("/rest/v1/campaigns") && method === "GET") {
      return Promise.resolve(response({
        id: campaign,
        owner_id: ownerId,
        status: "completed",
        deadline: "2026-01-01T00:00:00.000Z",
      }));
    }
    if (url.includes("/rest/v1/profiles") && method === "GET") return Promise.resolve(response({ role: "user" }));
    return Promise.reject(new Error(`Unexpected HTTP: ${method} ${url}`));
  }) as typeof fetch;
  try {
    const result = await handlers[2](request({ campaign_id: campaign }, true, "cancel-donation"));
    assert(result.status === 403, `Expected 403, got ${result.status}`);
    assert(!calls.some((call) => call.url.includes("/rest/v1/donations") || call.url.includes("midtrans.com")), "Non-owner non-admin must not cancel campaign donations");
  } finally { globalThis.fetch = originalFetch; }
});

Deno.test("sync-donation-status: expired pending donation absent on Midtrans (404) cancels locally", async () => {
  const calls: { url: string; method: string; body: string }[] = [];
  globalThis.fetch = ((input: string | URL | Request, init?: RequestInit) => {
    const url = input instanceof Request ? input.url : String(input);
    const method = init?.method ?? (input instanceof Request ? input.method : "GET");
    calls.push({ url, method, body: String(init?.body ?? "") });
    if (url.endsWith("/auth/v1/user")) return Promise.resolve(response({ id: donorId, email: "donor@student.its.ac.id" }));
    if (url.includes("/rest/v1/donations") && method === "GET") {
      return Promise.resolve(response([
        {
          id: donationId,
          payment_transactions: [
            { order_id: "ITSB-expired", expiry_time: new Date(Date.now() - 60000).toISOString() },
          ],
        },
      ]));
    }
    if (url.includes("/v2/ITSB-expired/status")) return Promise.resolve(response({ status_code: "404" }, 404));
    if (url.includes("/rpc/cancel_pending_donation_local") && method === "POST") return Promise.resolve(response("cancel"));
    return Promise.reject(new Error(`Unexpected HTTP: ${method} ${url}`));
  }) as typeof fetch;
  try {
    const result = await handlers[3](request({ donation_id: donationId }, true, "sync-donation-status"));
    assert(result.status === 200, `Expected 200, got ${result.status}`);
    const payload = await result.json();
    assert(payload.result === "synced", `Expected result "synced", got ${payload.result}`);
    assert(
      calls.some((call) =>
        call.method === "POST" &&
        call.url.includes("/rpc/cancel_pending_donation_local") &&
        call.body.includes('"p_order_id":"ITSB-expired"') &&
        call.body.includes('"p_reason":"expired_before_midtrans"')
      ),
      "Must call /rpc/cancel_pending_donation_local for expired pending donation absent on Midtrans",
    );
  } finally { globalThis.fetch = originalFetch; }
});

Deno.test("env: DEFAULT_MIDTRANS_FINISH_URL uses itsbisa deep-link scheme", () => {
  assert(
    DEFAULT_MIDTRANS_FINISH_URL === "itsbisa://payment-finish",
    `Expected DEFAULT_MIDTRANS_FINISH_URL to be "itsbisa://payment-finish", got ${DEFAULT_MIDTRANS_FINISH_URL}`,
  );
});

Deno.test("env: isAllowedFinishUrl validates allowed and rejected values", () => {
  const allowed = [
    "itsbisa://payment-finish",
    "https://itsbisa.pages.dev/",
    "http://localhost:4754/",
    "http://127.0.0.1:8080/",
  ];
  for (const url of allowed) {
    assert(isAllowedFinishUrl(url), `Expected finish URL to be allowed: ${url}`);
  }

  const rejected: unknown[] = [
    "http://example.com/",
    "javascript:alert(1)",
    "data:text/html,x",
    "",
    "   ",
    `https://itsbisa.pages.dev/${"a".repeat(500)}`,
    null,
    undefined,
    123,
    true,
    {},
    ["https://itsbisa.pages.dev/"],
  ];
  for (const value of rejected) {
    assert(!isAllowedFinishUrl(value), `Expected finish URL to be rejected: ${String(value)}`);
  }
});

Deno.test("env: midtransFinishUrl prefers valid request, falls back to env, then default", () => {
  const previous = Deno.env.get("MIDTRANS_FINISH_URL");
  try {
    Deno.env.set("MIDTRANS_FINISH_URL", "https://itsbisa.pages.dev/");

    assert(
      midtransFinishUrl("http://localhost:4754/") === "http://localhost:4754/",
      "Must return valid requested finish URL",
    );
    assert(
      midtransFinishUrl("  itsbisa://payment-finish  ") === "itsbisa://payment-finish",
      "Must trim valid requested finish URL",
    );
    assert(
      midtransFinishUrl("http://example.com/") === "https://itsbisa.pages.dev/",
      "Must fall back to MIDTRANS_FINISH_URL when requested URL is invalid",
    );
    assert(
      midtransFinishUrl(undefined) === "https://itsbisa.pages.dev/",
      "Must fall back to MIDTRANS_FINISH_URL when requested URL is omitted",
    );

    Deno.env.set("MIDTRANS_FINISH_URL", "http://example.com/");
    assert(
      midtransFinishUrl(undefined) === DEFAULT_MIDTRANS_FINISH_URL,
      "Must fall back to DEFAULT_MIDTRANS_FINISH_URL when env URL is invalid",
    );
    assert(
      midtransFinishUrl("javascript:alert(1)") === DEFAULT_MIDTRANS_FINISH_URL,
      "Must fall back to DEFAULT_MIDTRANS_FINISH_URL when both request and env are invalid",
    );

    Deno.env.delete("MIDTRANS_FINISH_URL");
    assert(
      midtransFinishUrl(undefined) === DEFAULT_MIDTRANS_FINISH_URL,
      "Must fall back to DEFAULT_MIDTRANS_FINISH_URL when env is unset",
    );
    assert(
      midtransFinishUrl("http://127.0.0.1:8080/") === "http://127.0.0.1:8080/",
      "Must still return valid requested finish URL when env is unset",
    );
  } finally {
    if (previous === undefined) {
      Deno.env.delete("MIDTRANS_FINISH_URL");
    } else {
      Deno.env.set("MIDTRANS_FINISH_URL", previous);
    }
  }
});

Deno.test("create-donation: passes finish/error/unfinish callbacks via midtransFinishUrl(body.finish_url)", async () => {
  const source = await Deno.readTextFile(new URL("./create-donation/index.ts", import.meta.url));
  assert(
    /const\s+finishUrl\s*=\s*midtransFinishUrl\(\s*body\.finish_url\s*\)/.test(source) &&
      /callbacks:\s*\{\s*finish:\s*finishUrl,\s*error:\s*finishUrl,\s*unfinish:\s*finishUrl\s*\}/.test(source),
    "create-donation/index.ts must pass finish, error, and unfinish callbacks via midtransFinishUrl(body.finish_url)",
  );
});
