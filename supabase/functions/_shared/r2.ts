// R2 writes for the upload Edge Function (A8.3b), S3 API signed with
// aws4fetch (SigV4). Credentials come only from the function's secrets and are
// never logged or returned.
//
// Every PUT carries `If-None-Match: *` (create-once). R2 evaluates it
// atomically and answers 412 PreconditionFailed when the key already exists:
//   https://developers.cloudflare.com/r2/api/s3/api/ (PutObject: If-None-Match)
//   https://developers.cloudflare.com/r2/reference/consistency/
// The storage key is 128 random bits from the database, so 412 should never
// happen; it is reported as `key_conflict` instead of overwriting.

import { AwsClient } from "aws4fetch";

export type PutResult = "ok" | "exists" | "failed";

export interface R2Config {
  accountId: string;
  accessKeyId: string;
  secretAccessKey: string;
  bucket: string;
}

export const R2_ENV_NAMES = [
  "R2_ACCOUNT_ID",
  "R2_ACCESS_KEY_ID",
  "R2_SECRET_ACCESS_KEY",
  "R2_BUCKET",
] as const;

/** Reads the config; returns the names that are missing (never values). */
export function readR2Config(
  get: (name: string) => string | undefined,
): { config: R2Config | null; missing: string[] } {
  const missing = R2_ENV_NAMES.filter((n) => !get(n));
  if (missing.length > 0) return { config: null, missing };
  return {
    config: {
      accountId: get("R2_ACCOUNT_ID")!,
      accessKeyId: get("R2_ACCESS_KEY_ID")!,
      secretAccessKey: get("R2_SECRET_ACCESS_KEY")!,
      bucket: get("R2_BUCKET")!,
    },
    missing: [],
  };
}

const KEY_RE = /^(full|thumb)\/[0-9a-f]{32}\.webp$/;

export type DeleteResult = "ok" | "failed";

/**
 * R2 DELETE for the cleanup function (A8.5). S3 DeleteObject answers 204 also
 * for a key that does not exist, and a 404 is treated the same way: the goal
 * "this object is gone" holds either way. Same key whitelist as the PUT.
 */
export function makeR2Delete(
  config: R2Config,
): (key: string) => Promise<DeleteResult> {
  const client = new AwsClient({
    accessKeyId: config.accessKeyId,
    secretAccessKey: config.secretAccessKey,
    service: "s3",
    region: "auto",
  });
  const base =
    `https://${config.accountId}.r2.cloudflarestorage.com/${config.bucket}/`;

  return async (key) => {
    if (!KEY_RE.test(key)) return "failed";
    try {
      const res = await client.fetch(base + key, { method: "DELETE" });
      await res.body?.cancel();
      return res.ok || res.status === 404 ? "ok" : "failed";
    } catch {
      return "failed";
    }
  };
}

export function makeR2Put(
  config: R2Config,
): (key: string, body: Uint8Array) => Promise<PutResult> {
  const client = new AwsClient({
    accessKeyId: config.accessKeyId,
    secretAccessKey: config.secretAccessKey,
    service: "s3",
    region: "auto",
  });
  const base =
    `https://${config.accountId}.r2.cloudflarestorage.com/${config.bucket}/`;

  return async (key, body) => {
    // Defence in depth: only the two variant paths of a database key.
    if (!KEY_RE.test(key)) return "failed";
    try {
      const res = await client.fetch(base + key, {
        method: "PUT",
        body,
        headers: {
          "Content-Type": "image/webp",
          "Cache-Control": "public, max-age=31536000, immutable",
          "If-None-Match": "*",
        },
      });
      // The body may echo request details: drop it unread.
      await res.body?.cancel();
      if (res.ok) return "ok";
      if (res.status === 412) return "exists";
      return "failed";
    } catch {
      return "failed";
    }
  };
}
