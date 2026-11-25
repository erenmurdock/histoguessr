// admin-upload: the request flow (A8.3b), with every outside dependency
// injected so it can be tested without network, Supabase or R2.
//
// Order (each step only runs if the previous one passed):
//   1. CORS / preflight, method, bearer token, multipart content type,
//      Content-Length present and small enough      (headers only)
//   2. admin_reserve_upload() with the CALLER'S JWT   (admin + aal2 gate)
//      -> the request body is NOT read before this succeeds
//   3. read the body (capped), exactly two file fields: full, thumb
//   4. byte limits, WebP inspection of both files, size rules
//   5. SHA-256 of the full file (lowercase hex, 64 characters)
//   6. R2 PUT full/<key>, then thumb/<key> (If-None-Match: *)
//   7. admin_complete_upload(upload_id, w, h, bytes, bytes, sha256)
//
// A refusal after step 2 leaves the reservation open until it expires
// (24 h; at most 20 open per admin). Files written in step 6 before a later
// failure are orphans (cleanup: content/tools/upload/r2_orphans.py).
// Responses carry only a constant error code. Logs carry only an event name,
// the code and the upload id: never tokens, keys, file bytes or RPC messages.

import { corsHeaders, isOriginAllowed } from "../_shared/cors.ts";
import type { PutResult } from "../_shared/r2.ts";
import {
  inspectWebp,
  MAX_FULL_BYTES,
  MAX_THUMB_BYTES,
  pairProblem,
} from "../_shared/webp.ts";

export interface RpcError {
  message?: string;
  code?: string;
}

export interface RpcResult {
  data: unknown;
  error: RpcError | null;
}

export interface UploadDeps {
  allowedOrigins: readonly string[];
  /** Calls a public RPC as the user who owns [jwt]. */
  rpc(
    jwt: string,
    fn: string,
    args?: Record<string, unknown>,
  ): Promise<RpcResult>;
  putObject(key: string, body: Uint8Array): Promise<PutResult>;
  log(event: string, fields?: Record<string, string>): void;
}

/** Two files plus multipart overhead. */
export const MAX_BODY_BYTES = MAX_FULL_BYTES + MAX_THUMB_BYTES + 64 * 1024;

const STATUS: Record<string, number> = {
  bad_request: 400,
  admin_required: 403,
  mfa_required: 403,
  origin_not_allowed: 403,
  method_not_allowed: 405,
  duplicate_image: 409,
  key_conflict: 409,
  upload_invalid: 409,
  length_required: 411,
  file_too_large: 413,
  payload_too_large: 413,
  invalid_dimensions: 422,
  invalid_upload: 422,
  invalid_webp: 422,
  thumb_mismatch: 422,
  webp_animated: 422,
  webp_metadata: 422,
  too_many_uploads: 429,
  server_error: 500,
  storage_failed: 502,
};

/** RPC error messages that may be passed on as they are. */
const RPC_CODES = new Set([
  "admin_required",
  "mfa_required",
  "too_many_uploads",
  "upload_invalid",
  "duplicate_image",
  "invalid_upload",
]);

const UUID_RE =
  /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/;
const STORAGE_KEY_RE = /^[0-9a-f]{32}\.webp$/;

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

/** Maps an RPC refusal to one of our constant codes. */
export function rpcErrorCode(error: RpcError): string {
  const message = error.message ?? "";
  if (RPC_CODES.has(message)) return message;
  // No session / bad or expired JWT / no EXECUTE: same answer.
  if (
    message === "not_authenticated" || error.code === "42501" ||
    (error.code ?? "").startsWith("PGRST3")
  ) {
    return "admin_required";
  }
  return "server_error";
}

async function readCapped(
  body: ReadableStream<Uint8Array> | null,
  max: number,
): Promise<Uint8Array | null> {
  if (body === null) return new Uint8Array(0);
  const reader = body.getReader();
  const parts: Uint8Array[] = [];
  let total = 0;
  for (;;) {
    const { done, value } = await reader.read();
    if (done) break;
    total += value.length;
    if (total > max) {
      await reader.cancel();
      return null;
    }
    parts.push(value);
  }
  const out = new Uint8Array(total);
  let off = 0;
  for (const p of parts) {
    out.set(p, off);
    off += p.length;
  }
  return out;
}

export async function sha256Hex(bytes: Uint8Array): Promise<string> {
  const digest = new Uint8Array(await crypto.subtle.digest("SHA-256", bytes));
  // Lowercase hex, 64 characters: admin_complete_upload wants ^[0-9a-f]{64}$.
  return Array.from(digest, (b) => b.toString(16).padStart(2, "0")).join("");
}

export async function handleUpload(
  req: Request,
  deps: UploadDeps,
): Promise<Response> {
  const origin = req.headers.get("Origin");
  const cors = corsHeaders(origin, deps.allowedOrigins);
  let uploadId = "";
  const fail = (code: string): Response => {
    deps.log("upload_refused", uploadId ? { code, upload_id: uploadId } : {
      code,
    });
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

  const auth = req.headers.get("Authorization") ?? "";
  const match = /^Bearer ([A-Za-z0-9._~+/=-]+)$/.exec(auth);
  if (!match) return fail("admin_required");
  const jwt = match[1];

  const contentType = req.headers.get("Content-Type") ?? "";
  if (!/^multipart\/form-data;\s*boundary=/i.test(contentType)) {
    return fail("bad_request");
  }
  const lengthHeader = req.headers.get("Content-Length");
  if (lengthHeader === null || !/^\d{1,10}$/.test(lengthHeader)) {
    return fail("length_required");
  }
  if (Number(lengthHeader) > MAX_BODY_BYTES) return fail("payload_too_large");

  // --- 2. authorisation (before the body is read) --------------------------
  const reserved = await deps.rpc(jwt, "admin_reserve_upload");
  if (reserved.error) return fail(rpcErrorCode(reserved.error));
  const r = reserved.data as Record<string, unknown> | null;
  if (
    !r || typeof r.upload_id !== "string" || !UUID_RE.test(r.upload_id) ||
    typeof r.storage_key !== "string" || !STORAGE_KEY_RE.test(r.storage_key)
  ) {
    return fail("server_error");
  }
  uploadId = r.upload_id;
  const storageKey = r.storage_key;

  // --- 3. body ----------------------------------------------------------------
  const raw = await readCapped(req.body, MAX_BODY_BYTES);
  if (raw === null) return fail("payload_too_large");
  let form: FormData;
  try {
    form = await new Response(raw, { headers: { "Content-Type": contentType } })
      .formData();
  } catch {
    return fail("bad_request");
  }
  const names = [...form.keys()].sort();
  if (names.length !== 2 || names[0] !== "full" || names[1] !== "thumb") {
    return fail("bad_request");
  }
  const fullPart = form.get("full");
  const thumbPart = form.get("thumb");
  if (!(fullPart instanceof Blob) || !(thumbPart instanceof Blob)) {
    return fail("bad_request");
  }
  if (fullPart.size > MAX_FULL_BYTES || thumbPart.size > MAX_THUMB_BYTES) {
    return fail("file_too_large");
  }
  const full = new Uint8Array(await fullPart.arrayBuffer());
  const thumb = new Uint8Array(await thumbPart.arrayBuffer());

  // --- 4. WebP + size rules ---------------------------------------------------
  const fullInfo = inspectWebp(full);
  if (!fullInfo.ok) return fail(fullInfo.error);
  const thumbInfo = inspectWebp(thumb);
  if (!thumbInfo.ok) return fail(thumbInfo.error);
  const problem = pairProblem(
    [fullInfo.width, fullInfo.height],
    [thumbInfo.width, thumbInfo.height],
    full.length,
    thumb.length,
  );
  if (problem) return fail(problem);

  // --- 5. checksum ------------------------------------------------------------
  const sha256 = await sha256Hex(full);

  // --- 6. R2 ------------------------------------------------------------------
  for (const [variant, bytes] of [["full", full], ["thumb", thumb]] as const) {
    const put = await deps.putObject(`${variant}/${storageKey}`, bytes);
    if (put === "exists") return fail("key_conflict");
    if (put !== "ok") return fail("storage_failed");
  }

  // --- 7. complete --------------------------------------------------------------
  const done = await deps.rpc(jwt, "admin_complete_upload", {
    p_upload_id: uploadId,
    p_width: fullInfo.width,
    p_height: fullInfo.height,
    p_bytes_full: full.length,
    p_bytes_thumb: thumb.length,
    p_sha256: sha256,
  });
  if (done.error) return fail(rpcErrorCode(done.error));

  deps.log("upload_complete", { upload_id: uploadId });
  return json(200, {
    upload_id: uploadId,
    storage_key: storageKey,
    width: fullInfo.width,
    height: fullInfo.height,
  }, cors);
}
