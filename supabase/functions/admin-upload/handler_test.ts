// Optional Deno tests for the upload flow (no network, fake RPC and R2).
// Run: deno test supabase/functions/admin-upload/
import { assert, assertEquals } from "@std/assert";
import type { PutResult } from "../_shared/r2.ts";
import {
  handleUpload,
  MAX_BODY_BYTES,
  rpcErrorCode,
  sha256Hex,
  type RpcResult,
  type UploadDeps,
} from "./handler.ts";

const ORIGIN = "http://localhost:5000";
const UPLOAD_ID = "11111111-2222-4333-8444-555555555555";
const KEY = "0123456789abcdef0123456789abcdef.webp";

/** Header-only VP8 file: RIFF + one key-frame `VP8 ` chunk of [w] x [h]. */
function fakeWebp(w: number, h: number, extra = 0): Uint8Array {
  const payload = new Uint8Array(10 + extra);
  payload.set([0x10, 0x00, 0x00, 0x9d, 0x01, 0x2a]);
  payload[6] = w & 0xff;
  payload[7] = w >> 8;
  payload[8] = h & 0xff;
  payload[9] = h >> 8;
  const padded = payload.length + (payload.length & 1);
  const out = new Uint8Array(20 + padded);
  const view = new DataView(out.buffer);
  out.set([0x52, 0x49, 0x46, 0x46]); // RIFF
  view.setUint32(4, out.length - 8, true);
  out.set([0x57, 0x45, 0x42, 0x50], 8); // WEBP
  out.set([0x56, 0x50, 0x38, 0x20], 12); // "VP8 "
  view.setUint32(16, payload.length, true);
  out.set(payload, 20);
  return out;
}

interface Calls {
  rpc: { fn: string; args?: Record<string, unknown> }[];
  puts: string[];
  logs: { event: string; fields?: Record<string, string> }[];
}

function deps(
  over: {
    reserve?: RpcResult;
    complete?: RpcResult;
    put?: PutResult[];
  } = {},
): { deps: UploadDeps; calls: Calls } {
  const calls: Calls = { rpc: [], puts: [], logs: [] };
  const puts = [...(over.put ?? ["ok", "ok"])];
  return {
    calls,
    deps: {
      allowedOrigins: [ORIGIN],
      rpc(_jwt, fn, args) {
        calls.rpc.push({ fn, args });
        if (fn === "admin_reserve_upload") {
          return Promise.resolve(
            over.reserve ??
              { data: { upload_id: UPLOAD_ID, storage_key: KEY }, error: null },
          );
        }
        return Promise.resolve(
          over.complete ?? { data: { upload_id: UPLOAD_ID }, error: null },
        );
      },
      putObject(key) {
        calls.puts.push(key);
        return Promise.resolve(puts.shift() ?? "failed");
      },
      log(event, fields) {
        calls.logs.push({ event, fields });
      },
    },
  };
}

async function multipart(
  parts: Record<string, Uint8Array>,
): Promise<{ body: Uint8Array; type: string }> {
  const form = new FormData();
  for (const [name, bytes] of Object.entries(parts)) {
    form.append(name, new Blob([bytes]), `${name}.webp`);
  }
  const res = new Response(form);
  return {
    body: new Uint8Array(await res.arrayBuffer()),
    type: res.headers.get("Content-Type")!,
  };
}

/** A request whose body stream counts how often it was pulled. */
function countingRequest(
  body: Uint8Array,
  headers: Record<string, string>,
): { req: Request; pulls: () => number } {
  let pulls = 0;
  // highWaterMark 0: pull() only runs when someone actually reads.
  const stream = new ReadableStream<Uint8Array>({
    pull(controller) {
      pulls++;
      controller.enqueue(body);
      controller.close();
    },
  }, { highWaterMark: 0 });
  const req = new Request("https://example.test/admin-upload", {
    method: "POST",
    headers,
    body: stream,
    // @ts-ignore: needed for a streamed body in some runtimes
    duplex: "half",
  });
  return { req, pulls: () => pulls };
}

async function validRequest(
  full = fakeWebp(1600, 1000),
  thumb = fakeWebp(480, 300),
) {
  const { body, type } = await multipart({ full, thumb });
  return countingRequest(body, {
    "Origin": ORIGIN,
    "Authorization": "Bearer header.payload.signature",
    "Content-Type": type,
    "Content-Length": String(body.length),
  });
}

async function errorOf(res: Response): Promise<string> {
  return ((await res.json()) as { error: string }).error;
}

Deno.test("happy path: reserve, two PUTs, complete with lowercase sha256", async () => {
  const { deps: d, calls } = deps();
  const full = fakeWebp(1600, 1000);
  const { req } = await validRequest(full);
  const res = await handleUpload(req, d);
  assertEquals(res.status, 200);
  assertEquals(await res.json(), {
    upload_id: UPLOAD_ID,
    storage_key: KEY,
    width: 1600,
    height: 1000,
  });
  assertEquals(res.headers.get("Access-Control-Allow-Origin"), ORIGIN);
  assertEquals(calls.puts, [`full/${KEY}`, `thumb/${KEY}`]);
  assertEquals(calls.rpc.map((c) => c.fn), [
    "admin_reserve_upload",
    "admin_complete_upload",
  ]);
  const args = calls.rpc[1].args!;
  assertEquals(args.p_sha256, await sha256Hex(full));
  assert(/^[0-9a-f]{64}$/.test(args.p_sha256 as string));
  assertEquals(args.p_width, 1600);
  assertEquals(args.p_height, 1000);
});

Deno.test("unauthorised: the body is never read and R2 is not called", async () => {
  for (const message of ["admin_required", "mfa_required"]) {
    const { deps: d, calls } = deps({
      reserve: { data: null, error: { message, code: "42501" } },
    });
    const { req, pulls } = await validRequest();
    const res = await handleUpload(req, d);
    assertEquals(res.status, 403);
    assertEquals(await errorOf(res), message);
    assertEquals(pulls(), 0);
    assertEquals(req.bodyUsed, false);
    assertEquals(calls.puts, []);
  }
});

Deno.test("no bearer token: refused before any RPC", async () => {
  const { deps: d, calls } = deps();
  const { body, type } = await multipart({
    full: fakeWebp(1600, 1000),
    thumb: fakeWebp(480, 300),
  });
  const { req, pulls } = countingRequest(body, {
    "Origin": ORIGIN,
    "Content-Type": type,
    "Content-Length": String(body.length),
  });
  const res = await handleUpload(req, d);
  assertEquals(await errorOf(res), "admin_required");
  assertEquals(calls.rpc, []);
  assertEquals(pulls(), 0);
});

Deno.test("header checks run before the RPC", async () => {
  const base = {
    "Origin": ORIGIN,
    "Authorization": "Bearer a.b.c",
    "Content-Type": "multipart/form-data; boundary=x",
  };
  const cases: [Record<string, string>, string][] = [
    [{ ...base }, "length_required"],
    [{ ...base, "Content-Length": String(MAX_BODY_BYTES + 1) }, "payload_too_large"],
    [{ ...base, "Content-Type": "application/json", "Content-Length": "2" }, "bad_request"],
    [{ ...base, "Origin": "https://evil.example", "Content-Length": "2" }, "origin_not_allowed"],
  ];
  for (const [headers, code] of cases) {
    const { deps: d, calls } = deps();
    const { req, pulls } = countingRequest(new Uint8Array(2), headers);
    const res = await handleUpload(req, d);
    assertEquals(await errorOf(res), code);
    assertEquals(calls.rpc, []);
    assertEquals(pulls(), 0);
  }
});

Deno.test("preflight: allowed origin gets CORS headers, others 403", async () => {
  const { deps: d } = deps();
  const ok = await handleUpload(
    new Request("https://example.test", {
      method: "OPTIONS",
      headers: { Origin: ORIGIN },
    }),
    d,
  );
  assertEquals(ok.status, 204);
  assertEquals(ok.headers.get("Access-Control-Allow-Origin"), ORIGIN);
  const bad = await handleUpload(
    new Request("https://example.test", {
      method: "OPTIONS",
      headers: { Origin: "https://evil.example" },
    }),
    d,
  );
  assertEquals(bad.status, 403);
  assertEquals(bad.headers.get("Access-Control-Allow-Origin"), null);
});

Deno.test("method other than POST", async () => {
  const { deps: d } = deps();
  const res = await handleUpload(
    new Request("https://example.test", { method: "GET" }),
    d,
  );
  assertEquals(res.status, 405);
});

Deno.test("too many uploads is passed on", async () => {
  const { deps: d } = deps({
    reserve: { data: null, error: { message: "too_many_uploads", code: "55000" } },
  });
  const { req, pulls } = await validRequest();
  const res = await handleUpload(req, d);
  assertEquals(res.status, 429);
  assertEquals(pulls(), 0);
});

Deno.test("malformed reservation answer is a server error", async () => {
  const { deps: d, calls } = deps({
    reserve: { data: { upload_id: UPLOAD_ID, storage_key: "../x.webp" }, error: null },
  });
  const { req } = await validRequest();
  const res = await handleUpload(req, d);
  assertEquals(await errorOf(res), "server_error");
  assertEquals(calls.puts, []);
});

Deno.test("wrong fields are refused after authorisation", async () => {
  const { deps: d, calls } = deps();
  const { body, type } = await multipart({ full: fakeWebp(1600, 1000) });
  const { req } = countingRequest(body, {
    "Origin": ORIGIN,
    "Authorization": "Bearer a.b.c",
    "Content-Type": type,
    "Content-Length": String(body.length),
  });
  const res = await handleUpload(req, d);
  assertEquals(await errorOf(res), "bad_request");
  assertEquals(calls.puts, []);
});

Deno.test("invalid files and size rules", async () => {
  const cases: [Uint8Array, Uint8Array, string][] = [
    [new Uint8Array([1, 2, 3]), fakeWebp(480, 300), "invalid_webp"],
    [fakeWebp(999, 600), fakeWebp(480, 288), "invalid_dimensions"],
    [fakeWebp(1600, 1000), fakeWebp(480, 200), "thumb_mismatch"],
    [fakeWebp(1600, 1000, 3 * 1024 * 1024), fakeWebp(480, 300), "file_too_large"],
  ];
  for (const [full, thumb, code] of cases) {
    const { deps: d, calls } = deps();
    const { req } = await validRequest(full, thumb);
    const res = await handleUpload(req, d);
    assertEquals(await errorOf(res), code);
    assertEquals(calls.puts, []);
    assertEquals(calls.rpc.map((c) => c.fn), ["admin_reserve_upload"]);
  }
});

Deno.test("R2 conflict and failure stop before complete", async () => {
  for (
    const [put, code] of [
      [["exists"], "key_conflict"],
      [["failed"], "storage_failed"],
      [["ok", "failed"], "storage_failed"],
    ] as [PutResult[], string][]
  ) {
    const { deps: d, calls } = deps({ put });
    const { req } = await validRequest();
    const res = await handleUpload(req, d);
    assertEquals(await errorOf(res), code);
    assertEquals(calls.rpc.map((c) => c.fn), ["admin_reserve_upload"]);
  }
});

Deno.test("complete refusals are passed on", async () => {
  for (const message of ["duplicate_image", "upload_invalid", "invalid_upload"]) {
    const { deps: d } = deps({
      complete: { data: null, error: { message, code: "55000" } },
    });
    const { req } = await validRequest();
    assertEquals(await errorOf(await handleUpload(req, d)), message);
  }
});

Deno.test("logs carry no token, key or RPC text", async () => {
  const { deps: d, calls } = deps({
    reserve: { data: null, error: { message: "some internal text", code: "XX000" } },
  });
  const { req } = await validRequest();
  const res = await handleUpload(req, d);
  assertEquals(await errorOf(res), "server_error");
  const logged = JSON.stringify(calls.logs);
  assert(!logged.includes("header.payload.signature"));
  assert(!logged.includes("some internal text"));
});

Deno.test("rpcErrorCode", () => {
  assertEquals(rpcErrorCode({ message: "not_authenticated" }), "admin_required");
  assertEquals(rpcErrorCode({ message: "permission denied", code: "42501" }), "admin_required");
  assertEquals(rpcErrorCode({ message: "JWT expired", code: "PGRST301" }), "admin_required");
  assertEquals(rpcErrorCode({ message: "boom", code: "XX000" }), "server_error");
});
