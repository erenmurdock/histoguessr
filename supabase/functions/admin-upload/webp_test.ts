// Optional Deno tests (K9: Deno is not required; the Dart tests read the same
// vectors). Run: deno test supabase/functions/admin-upload/
import { assertEquals } from "@std/assert";
import { inspectWebp, pairProblem } from "../_shared/webp.ts";

interface Vector {
  name: string;
  note: string;
  data: string;
  expect: { ok: boolean; width?: number; height?: number; error?: string };
}

interface PairCase {
  name: string;
  full: [number, number];
  thumb: [number, number];
  bytes_full: number;
  bytes_thumb: number;
  expect: string | null;
}

const file = JSON.parse(
  await Deno.readTextFile(
    new URL("../_shared/testdata/webp_vectors.json", import.meta.url),
  ),
) as { vectors: Vector[]; pair_cases: PairCase[] };

function decode(b64: string): Uint8Array {
  const bin = atob(b64);
  const out = new Uint8Array(bin.length);
  for (let i = 0; i < bin.length; i++) out[i] = bin.charCodeAt(i);
  return out;
}

for (const v of file.vectors) {
  Deno.test(`inspectWebp ${v.name}: ${v.note}`, () => {
    const result = inspectWebp(decode(v.data));
    if (v.expect.ok) {
      assertEquals(result, {
        ok: true,
        width: v.expect.width!,
        height: v.expect.height!,
      });
    } else {
      assertEquals(result, { ok: false, error: v.expect.error! });
    }
  });
}

for (const c of file.pair_cases) {
  Deno.test(`pairProblem ${c.name}`, () => {
    assertEquals(
      pairProblem(c.full, c.thumb, c.bytes_full, c.bytes_thumb),
      c.expect,
    );
  });
}
