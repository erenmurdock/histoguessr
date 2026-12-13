// admin-file-cleanup Edge Function (A8.5): removes the R2 objects of deleted
// draft images. The flow, in this order:
//
//   1. headers only (Origin, method, bearer token); the body is never read
//   2. `admin_list_file_removals` with the CALLER's JWT: this is the
//      authorisation (admin + aal2, enforced by the RPC) and the source of the
//      keys. Nothing the client sends is used as a key.
//   3. for every queued key: DELETE `full/<key>` and `thumb/<key>` in R2
//   4. `admin_finish_file_removals` with the keys whose BOTH objects are gone;
//      failed keys stay queued and are retried by the next call.
//
// Responses carry a constant error code or {deleted, failed}. Logs carry only
// an event name, a code and counts: never tokens, keys or RPC messages.

import { corsHeaders, isOriginAllowed } from "../_shared/cors.ts";
import type { DeleteResult } from "../_shared/r2.ts";
import { type RpcResult, rpcErrorCode } from "../admin-upload/handler.ts";

export interface CleanupDeps {
  allowedOrigins: readonly string[];
  /** Calls a public RPC as the user who owns [jwt]. */
  rpc(
    jwt: string,
    fn: string,
    args?: Record<string, unknown>,
  ): Promise<RpcResult>;
  deleteObject(key: string): Promise<DeleteResult>;
  log(event: string, fields?: Record<string, string>): void;
}

const STATUS: Record<string, number> = {
  admin_required: 403,
  mfa_required: 403,
  origin_not_allowed: 403,
  method_not_allowed: 405,
  server_error: 500,
  storage_failed: 502,
};

const STORAGE_KEY_RE = /^[0-9a-f]{32}\.webp$/;
const VARIANTS = ["full", "thumb"] as const;
/** Keys handled at the same time (two R2 requests each). */
const CHUNK = 10;

function json(
  status: number,
  body: unknown,
  cors: Record<string, string>,
): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...cors, "Content-Type": "application/json" },
  });
}

export async function handleCleanup(
  req: Request,
  deps: CleanupDeps,
): Promise<Response> {
  const origin = req.headers.get("Origin");
  const cors = corsHeaders(origin, deps.allowedOrigins);
  const fail = (code: string): Response => {
    deps.log("cleanup_refused", { code });
    return json(STATUS[code] ?? 500, { error: code }, cors);
  };

  // --- 1. headers only -----------------------------------------------------
  if (origin !== null && !isOriginAllowed(origin, deps.allowedOrigins)) {
    return fail("origin_not_allowed");
  }
  if (req.method === "OPTIONS") {
    return new Response(null, { status: 204, headers: cors });
  }
  if (req.method !== "POST") return fail("method_not_allowed");
  const bearer = /^Bearer ([A-Za-z0-9._~+/=-]+)$/.exec(
    req.headers.get("Authorization") ?? "",
  );
  if (bearer === null) return fail("admin_required");
  const jwt = bearer[1];

  // --- 2. authorisation + the keys, both from the RPC ----------------------
  const listed = await deps.rpc(jwt, "admin_list_file_removals");
  if (listed.error) return fail(rpcErrorCode(listed.error));
  const raw = (listed.data as { keys?: unknown } | null)?.keys;
  if (!Array.isArray(raw)) return fail("server_error");
  const keys = raw.filter((k): k is string =>
    typeof k === "string" && STORAGE_KEY_RE.test(k)
  );

  // --- 3. R2 ---------------------------------------------------------------
  const done: string[] = [];
  let failed = 0;
  for (let i = 0; i < keys.length; i += CHUNK) {
    const chunk = keys.slice(i, i + CHUNK);
    const results = await Promise.all(chunk.map(async (key) => {
      const r = await Promise.all(
        VARIANTS.map((v) => deps.deleteObject(`${v}/${key}`)),
      );
      return r.every((x) => x === "ok");
    }));
    results.forEach((ok, n) => {
      if (ok) done.push(chunk[n]);
      else failed += 1;
    });
  }

  // --- 4. tell the database what is gone -----------------------------------
  if (done.length > 0) {
    const fin = await deps.rpc(jwt, "admin_finish_file_removals", {
      p_keys: done,
    });
    if (fin.error) return fail("server_error");
  }

  deps.log("cleanup_done", {
    deleted: String(done.length),
    failed: String(failed),
  });
  return json(200, { deleted: done.length, failed }, cors);
}
