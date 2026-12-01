// Run: deno test --allow-env supabase/functions/payment_test.ts
// All HTTP is mocked; --allow-net is deliberately omitted.
const handlers: ((req: Request) => Promise<Response>)[] = [];
const originalServe = Deno.serve;
Deno.serve = ((handler: (req: Request) => Promise<Response>) => {
  handlers.push(handler);
  return {};
}) as typeof Deno.serve;
await import("./create-donation/index.ts");
await import("./midtrans-notification/index.ts");
Deno.serve = originalServe;

Deno.env.set("SUPABASE_URL", "https://unit-test.invalid");
Deno.env.set("ITSBISA_PUBLISHABLE_KEY", "sb_publishable_test");
Deno.env.set("ITSBISA_SECRET_KEY", "sb_secret_test");
Deno.env.set("MIDTRANS_SERVER_KEY", "SB-Mid-server-test");
const campaign = "00000000-0000-4000-8000-000000000001";
const valid = { campaign_id: campaign, request_id: campaign, amount: 5000, is_anonymous: false };
const originalFetch = globalThis.fetch;
function assert(value: unknown, message: string) { if (!value) throw new Error(message); }
function response(value: unknown, status = 200) {
  return new Response(JSON.stringify(value), { status, headers: { "Content-Type": "application/json" } });
}
function request(body: unknown, auth = true) {
  return new Request("https://unit-test.invalid/functions/v1/create-donation", {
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
