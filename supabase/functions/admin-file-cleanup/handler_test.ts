// Optional Deno tests for the cleanup flow (no network, fake RPC and R2).
// Run: deno test supabase/functions/admin-file-cleanup/
import { assert, assertEquals } from "@std/assert";
import type { DeleteResult } from "../_shared/r2.ts";
import type { RpcResult } from "../admin-upload/handler.ts";
import { type CleanupDeps, handleCleanup } from "./handler.ts";

const ORIGIN = "http://localhost:5000";
const K1 = "0123456789abcdef0123456789abcdef.webp";
const K2 = "fedcba9876543210fedcba9876543210.webp";

interface Calls {
  rpc: { fn: string; args?: Record<string, unknown> }[];
  deletes: string[];
  logs: { event: string; fields?: Record<string, string> }[];
}

function deps(
  over: {
    list?: RpcResult;
    finish?: RpcResult;
    del?: (key: string) => DeleteResult;
  } = {},
): { deps: CleanupDeps; calls: Calls } {
  const calls: Calls = { rpc: [], deletes: [], logs: [] };
  return {
    calls,
    deps: {
      allowedOrigins: [ORIGIN],
      rpc(_jwt, fn, args) {
        calls.rpc.push({ fn, args });
        if (fn === "admin_list_file_removals") {
          return Promise.resolve(
            over.list ?? { data: { keys: [K1, K2] }, error: null },
          );
        }
        return Promise.resolve(
          over.finish ?? { data: { removed: 2, pending: 0 }, error: null },
        );
      },
      deleteObject(key) {
        calls.deletes.push(key);
        return Promise.resolve(over.del ? over.del(key) : "ok");
      },
      log(event, fields) {
        calls.logs.push({ event, fields });
      },
    },
  };
}

function post(headers: Record<string, string> = {}): Request {
  return new Request("https://example.test/functions/v1/admin-file-cleanup", {
    method: "POST",
    headers: { Origin: ORIGIN, Authorization: "Bearer abc.def.ghi", ...headers },
  });
}

Deno.test("happy path: both variants of every key, then finish with the keys", async () => {
  const { deps: d, calls } = deps();
  const res = await handleCleanup(post(), d);
  assertEquals(res.status, 200);
  assertEquals(await res.json(), { deleted: 2, failed: 0 });
  assertEquals(calls.deletes.sort(), [
    `full/${K1}`,
    `full/${K2}`,
    `thumb/${K1}`,
    `thumb/${K2}`,
  ]);
  assertEquals(calls.rpc.map((c) => c.fn), [
    "admin_list_file_removals",
    "admin_finish_file_removals",
  ]);
  assertEquals(calls.rpc[1].args, { p_keys: [K1, K2] });
  assertEquals(res.headers.get("Access-Control-Allow-Origin"), ORIGIN);
});

Deno.test("a key is reported to the database only when BOTH objects are gone", async () => {
  const { deps: d, calls } = deps({
    del: (key) => (key === `thumb/${K2}` ? "failed" : "ok"),
  });
  const res = await handleCleanup(post(), d);
  assertEquals(res.status, 200);
  assertEquals(await res.json(), { deleted: 1, failed: 1 });
  assertEquals(calls.rpc[1].args, { p_keys: [K1] });
});

Deno.test("nothing deleted: the finish RPC is not called", async () => {
  const { deps: d, calls } = deps({ del: () => "failed" });
  const res = await handleCleanup(post(), d);
  assertEquals(await res.json(), { deleted: 0, failed: 2 });
  assertEquals(calls.rpc.length, 1);
});

Deno.test("empty queue: 200 and no R2 call", async () => {
  const { deps: d, calls } = deps({ list: { data: { keys: [] }, error: null } });
  const res = await handleCleanup(post(), d);
  assertEquals(await res.json(), { deleted: 0, failed: 0 });
  assertEquals(calls.deletes.length, 0);
  assertEquals(calls.rpc.length, 1);
});

Deno.test("keys of a wrong shape from the RPC are never used as R2 paths", async () => {
  const { deps: d, calls } = deps({
    list: { data: { keys: ["../etc/passwd", "full/" + K1, K1, 7, null] }, error: null },
  });
  await handleCleanup(post(), d);
  assertEquals(calls.deletes.sort(), [`full/${K1}`, `thumb/${K1}`]);
});

Deno.test("not an admin: the RPC refusal becomes admin_required and R2 is never touched", async () => {
  const { deps: d, calls } = deps({
    list: { data: null, error: { message: "admin_required", code: "42501" } },
  });
  const res = await handleCleanup(post(), d);
  assertEquals(res.status, 403);
  assertEquals(await res.json(), { error: "admin_required" });
  assertEquals(calls.deletes.length, 0);
});

Deno.test("aal1 admin: mfa_required", async () => {
  const { deps: d, calls } = deps({
    list: { data: null, error: { message: "mfa_required", code: "42501" } },
  });
  const res = await handleCleanup(post(), d);
  assertEquals(res.status, 403);
  assertEquals(await res.json(), { error: "mfa_required" });
  assertEquals(calls.deletes.length, 0);
});

Deno.test("no bearer token: refused before any RPC", async () => {
  const { deps: d, calls } = deps();
  const res = await handleCleanup(post({ Authorization: "" }), d);
  assertEquals(res.status, 403);
  assertEquals(calls.rpc.length, 0);
});

Deno.test("foreign origin: 403 without CORS headers and no RPC", async () => {
  const { deps: d, calls } = deps();
  const res = await handleCleanup(post({ Origin: "https://evil.example" }), d);
  assertEquals(res.status, 403);
  assertEquals(res.headers.get("Access-Control-Allow-Origin"), null);
  assertEquals(calls.rpc.length, 0);
});

Deno.test("preflight and wrong method", async () => {
  const { deps: d, calls } = deps();
  const pre = await handleCleanup(
    new Request("https://example.test/x", {
      method: "OPTIONS",
      headers: { Origin: ORIGIN },
    }),
    d,
  );
  assertEquals(pre.status, 204);
  const get = await handleCleanup(
    new Request("https://example.test/x", {
      method: "GET",
      headers: { Origin: ORIGIN, Authorization: "Bearer a.b.c" },
    }),
    d,
  );
  assertEquals(get.status, 405);
  assertEquals(calls.rpc.length, 0);
});

Deno.test("the request body is never read", async () => {
  const { deps: d } = deps();
  let pulls = 0;
  const body = new ReadableStream<Uint8Array>({
    pull(c) {
      pulls++;
      c.enqueue(new Uint8Array([1]));
      c.close();
    },
  }, { highWaterMark: 0 });
  const req = new Request("https://example.test/x", {
    method: "POST",
    headers: { Origin: ORIGIN, Authorization: "Bearer a.b.c" },
    body,
    // @ts-ignore Deno / undici require this for a streamed body
    duplex: "half",
  });
  await handleCleanup(req, d);
  assertEquals(pulls, 0);
});

Deno.test("finish RPC failure: server_error, and logs carry no keys or tokens", async () => {
  const { deps: d, calls } = deps({
    finish: { data: null, error: { message: "boom K1", code: "XX000" } },
  });
  const res = await handleCleanup(post(), d);
  assertEquals(res.status, 500);
  assertEquals(await res.json(), { error: "server_error" });
  const logged = JSON.stringify(calls.logs);
  assert(!logged.includes(K1) && !logged.includes("abc.def.ghi") && !logged.includes("boom"));
});
