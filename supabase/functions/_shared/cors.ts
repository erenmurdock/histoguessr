// CORS for the browser-called Edge Functions (A8.3b).
//
// Only origins listed in UPLOAD_ALLOWED_ORIGINS (comma separated, exact
// `scheme://host[:port]`, e.g. `http://localhost:5000`) get the
// Access-Control-* headers. CORS is a browser rule, not authorisation: the
// real gate is the admin RPC that runs with the caller's JWT.

const ORIGIN_RE = /^https?:\/\/[A-Za-z0-9.-]+(:\d{1,5})?$/;

/** Headers the Supabase Dart client sends with `functions.invoke`. */
const ALLOWED_HEADERS =
  "authorization, apikey, x-client-info, content-type, x-supabase-api-version";

/** Parses the env value; malformed entries are dropped (never wildcards). */
export function parseAllowedOrigins(raw: string | undefined | null): string[] {
  if (!raw) return [];
  return raw
    .split(",")
    .map((o) => o.trim())
    .filter((o) => ORIGIN_RE.test(o));
}

export function isOriginAllowed(
  origin: string | null,
  allowed: readonly string[],
): boolean {
  return origin !== null && allowed.includes(origin);
}

/** Response headers for [origin]; CORS headers only for an allowed origin. */
export function corsHeaders(
  origin: string | null,
  allowed: readonly string[],
): Record<string, string> {
  if (!isOriginAllowed(origin, allowed)) return { "Vary": "Origin" };
  return {
    "Access-Control-Allow-Origin": origin as string,
    "Access-Control-Allow-Methods": "POST, OPTIONS",
    "Access-Control-Allow-Headers": ALLOWED_HEADERS,
    "Access-Control-Max-Age": "600",
    "Vary": "Origin",
  };
}
