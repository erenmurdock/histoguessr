// admin-file-cleanup Edge Function (A8.5): wiring only; the flow is handler.ts.
//
// Same secrets as admin-upload (R2_ACCOUNT_ID, R2_ACCESS_KEY_ID,
// R2_SECRET_ACCESS_KEY, R2_BUCKET, UPLOAD_ALLOWED_ORIGINS); the R2 token needs
// permission to delete objects (docs/ops/a8_3_upload_setup.md). SUPABASE_URL
// and SUPABASE_ANON_KEY come from the runtime. The service_role key is NOT
// used: the RPCs run as the calling admin.

import { createClient } from "@supabase/supabase-js";
import { parseAllowedOrigins } from "../_shared/cors.ts";
import { makeR2Delete, readR2Config } from "../_shared/r2.ts";
import { type CleanupDeps, handleCleanup } from "./handler.ts";

const env = (name: string) => Deno.env.get(name) ?? undefined;

function log(event: string, fields: Record<string, string> = {}) {
  console.log(JSON.stringify({ fn: "admin-file-cleanup", event, ...fields }));
}

const supabaseUrl = env("SUPABASE_URL");
const anonKey = env("SUPABASE_ANON_KEY");
const { config: r2Config, missing } = readR2Config(env);
const allowedOrigins = parseAllowedOrigins(env("UPLOAD_ALLOWED_ORIGINS"));

const misconfigured: string[] = [
  ...(supabaseUrl ? [] : ["SUPABASE_URL"]),
  ...(anonKey ? [] : ["SUPABASE_ANON_KEY"]),
  ...missing,
  ...(allowedOrigins.length > 0 ? [] : ["UPLOAD_ALLOWED_ORIGINS"]),
];
if (misconfigured.length > 0) {
  // Names only, never values.
  log("misconfigured", { missing: misconfigured.join(",") });
}

const deps: CleanupDeps = {
  allowedOrigins,
  async rpc(jwt, fn, args) {
    const client = createClient(supabaseUrl!, anonKey!, {
      global: { headers: { Authorization: `Bearer ${jwt}` } },
      auth: { persistSession: false, autoRefreshToken: false },
    });
    const { data, error } = await client.rpc(fn, args ?? {});
    return {
      data,
      error: error ? { message: error.message, code: error.code } : null,
    };
  },
  deleteObject: r2Config
    ? makeR2Delete(r2Config)
    : () => Promise.resolve("failed"),
  log,
};

Deno.serve(async (req) => {
  if (misconfigured.length > 0) {
    return new Response(JSON.stringify({ error: "server_error" }), {
      status: 500,
      headers: { "Content-Type": "application/json" },
    });
  }
  try {
    return await handleCleanup(req, deps);
  } catch {
    log("cleanup_refused", { code: "server_error" });
    return new Response(JSON.stringify({ error: "server_error" }), {
      status: 500,
      headers: { "Content-Type": "application/json" },
    });
  }
});
