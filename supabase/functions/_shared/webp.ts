// WebP inspector and upload size rules (A8.3b).
//
// Mirrors app/lib/core/upload/webp_inspector.dart and upload_rules.dart rule
// for rule; both are tested against testdata/webp_vectors.json. Change both
// together and regenerate the vectors.
//
// The inspector reads the RIFF container and the frame headers only; it does
// not decode pixels. It accepts exactly:
//   - a simple file: one `VP8 ` or one `VP8L` chunk, or
//   - an extended file: `VP8X` (no flag except alpha) + optional `ALPH` +
//     one `VP8 ` (or `VP8X` + one `VP8L`), canvas size == frame size.
// Everything else is refused: metadata (ICCP / EXIF / XMP chunks or flags),
// animation (ANIM / ANMF or flag), unknown chunks, bytes after the last chunk
// or a RIFF size that is not the file size (polyglots), truncated files.

export type WebpErrorCode = "invalid_webp" | "webp_metadata" | "webp_animated";

export type WebpInspection =
  | { ok: true; width: number; height: number }
  | { ok: false; error: WebpErrorCode };

export type PairErrorCode =
  | "invalid_webp"
  | "file_too_large"
  | "invalid_dimensions"
  | "thumb_mismatch";

export const MAX_FULL_BYTES = 3 * 1024 * 1024; // = admin_complete_upload
export const MAX_THUMB_BYTES = 400 * 1024; // = admin_complete_upload
export const FULL_MAX_SIDE = 1600;
export const FULL_MIN_LONG_SIDE = 1000;
export const THUMB_MAX_SIDE = 480;

const MAX_CHUNKS = 32;
const METADATA_CHUNKS = new Set(["ICCP", "EXIF", "XMP "]);
const ANIMATION_CHUNKS = new Set(["ANIM", "ANMF"]);
const FLAG_ICC = 0x20;
const FLAG_ALPHA = 0x10;
const FLAG_EXIF = 0x08;
const FLAG_XMP = 0x04;
const FLAG_ANIMATION = 0x02;
const FLAG_RESERVED = 0xc1;

interface Chunk {
  fourcc: string;
  start: number;
  size: number;
}

const invalid: WebpInspection = { ok: false, error: "invalid_webp" };

function u16(b: Uint8Array, o: number): number {
  return b[o] | (b[o + 1] << 8);
}

function u24(b: Uint8Array, o: number): number {
  return b[o] | (b[o + 1] << 8) | (b[o + 2] << 16);
}

function u32(b: Uint8Array, o: number): number {
  // >>> 0 keeps it unsigned (JS bit operations are 32-bit signed).
  return (b[o] | (b[o + 1] << 8) | (b[o + 2] << 16) | (b[o + 3] << 24)) >>> 0;
}

function tag(b: Uint8Array, o: number): string {
  return String.fromCharCode(b[o], b[o + 1], b[o + 2], b[o + 3]);
}

/** [width, height] of a `VP8 ` / `VP8L` frame chunk, or null if malformed. */
function frameSize(b: Uint8Array, c: Chunk): [number, number] | null {
  const s = c.start;
  if (c.fourcc === "VP8 ") {
    if (c.size < 10) return null;
    if ((b[s] & 0x01) !== 0) return null; // must be a key frame
    const partition = (b[s] | (b[s + 1] << 8) | (b[s + 2] << 16)) >>> 5;
    if (partition > c.size - 10) return null;
    if (b[s + 3] !== 0x9d || b[s + 4] !== 0x01 || b[s + 5] !== 0x2a) {
      return null;
    }
    const w = u16(b, s + 6) & 0x3fff;
    const h = u16(b, s + 8) & 0x3fff;
    if (w === 0 || h === 0) return null;
    return [w, h];
  }
  if (c.fourcc === "VP8L") {
    if (c.size < 5) return null;
    if (b[s] !== 0x2f) return null;
    const bits = u32(b, s + 1);
    if (bits >>> 29 !== 0) return null; // version must be 0
    return [(bits & 0x3fff) + 1, ((bits >>> 14) & 0x3fff) + 1];
  }
  return null;
}

export function inspectWebp(b: Uint8Array): WebpInspection {
  const len = b.length;
  if (len < 20) return invalid;
  if (tag(b, 0) !== "RIFF" || tag(b, 8) !== "WEBP") return invalid;
  if (u32(b, 4) !== len - 8) return invalid;

  const chunks: Chunk[] = [];
  let off = 12;
  while (off < len) {
    if (len - off < 8) return invalid;
    const size = u32(b, off + 4);
    const start = off + 8;
    const end = start + size;
    if (end > len) return invalid;
    const next = end + (size & 1);
    if (next > len) return invalid;
    chunks.push({ fourcc: tag(b, off), start, size });
    if (chunks.length > MAX_CHUNKS) return invalid;
    off = next;
  }

  if (chunks.some((c) => METADATA_CHUNKS.has(c.fourcc))) {
    return { ok: false, error: "webp_metadata" };
  }
  if (chunks.some((c) => ANIMATION_CHUNKS.has(c.fourcc))) {
    return { ok: false, error: "webp_animated" };
  }

  const first = chunks[0];
  if (first.fourcc === "VP8 " || first.fourcc === "VP8L") {
    if (chunks.length !== 1) return invalid;
    const size = frameSize(b, first);
    return size ? { ok: true, width: size[0], height: size[1] } : invalid;
  }
  if (first.fourcc !== "VP8X" || first.size !== 10) return invalid;

  const s = first.start;
  const flags = b[s];
  if ((flags & (FLAG_ICC | FLAG_EXIF | FLAG_XMP)) !== 0) {
    return { ok: false, error: "webp_metadata" };
  }
  if ((flags & FLAG_ANIMATION) !== 0) {
    return { ok: false, error: "webp_animated" };
  }
  if ((flags & FLAG_RESERVED) !== 0) return invalid;
  if (b[s + 1] !== 0 || b[s + 2] !== 0 || b[s + 3] !== 0) return invalid;
  const canvasW = u24(b, s + 4) + 1;
  const canvasH = u24(b, s + 7) + 1;

  const rest = chunks.slice(1);
  let frame: Chunk;
  if (
    rest.length === 2 && rest[0].fourcc === "ALPH" && rest[1].fourcc === "VP8 "
  ) {
    if ((flags & FLAG_ALPHA) === 0 || rest[0].size < 1) return invalid;
    frame = rest[1];
  } else if (
    rest.length === 1 &&
    (rest[0].fourcc === "VP8 " || rest[0].fourcc === "VP8L")
  ) {
    frame = rest[0];
  } else {
    return invalid;
  }
  const size = frameSize(b, frame);
  if (!size || size[0] !== canvasW || size[1] !== canvasH) return invalid;
  return { ok: true, width: canvasW, height: canvasH };
}

/** round(side * target / long) with integers only (same result in Dart). */
function scaleSide(side: number, target: number, long: number): number {
  return Math.max(1, Math.floor((side * target * 2 + long) / (2 * long)));
}

/** Size of an image whose long side is at most [maxSide] (no upscaling). */
export function fitWithin(
  width: number,
  height: number,
  maxSide: number,
): [number, number] {
  const long = Math.max(width, height);
  if (long <= maxSide) return [width, height];
  return [scaleSide(width, maxSide, long), scaleSide(height, maxSide, long)];
}

/**
 * Rules for one upload: byte limits, full-size limits (long side 1000-1600)
 * and a thumbnail that is the full image scaled to 480 px (+-1 px rounding).
 * Null = fine.
 */
export function pairProblem(
  full: [number, number],
  thumb: [number, number],
  bytesFull: number,
  bytesThumb: number,
): PairErrorCode | null {
  if (bytesFull < 1 || bytesThumb < 1) return "invalid_webp";
  if (bytesFull > MAX_FULL_BYTES || bytesThumb > MAX_THUMB_BYTES) {
    return "file_too_large";
  }
  const [w, h] = full;
  const long = Math.max(w, h);
  if (
    w < 1 || h < 1 || w > FULL_MAX_SIDE || h > FULL_MAX_SIDE ||
    long < FULL_MIN_LONG_SIDE
  ) {
    return "invalid_dimensions";
  }
  const [tw, th] = fitWithin(w, h, THUMB_MAX_SIDE);
  if (Math.abs(thumb[0] - tw) > 1 || Math.abs(thumb[1] - th) > 1) {
    return "thumb_mismatch";
  }
  return null;
}
