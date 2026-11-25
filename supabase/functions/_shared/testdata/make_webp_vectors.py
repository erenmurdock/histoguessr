"""Builds the shared WebP inspector test vectors (A8.3b).

The same JSON file is read by the Dart tests (app/test/core/upload/) and by the
optional Deno tests (supabase/functions/_shared/webp_test.ts), so both
inspectors are checked against identical bytes and expectations.

Run once from the repository root (Pillow from the project .venv):
    .venv\\Scripts\\python supabase\\functions\\_shared\\testdata\\make_webp_vectors.py

The output (webp_vectors.json) is committed. Pillow may produce slightly
different bytes in another version; expectations do not depend on that.
Expected values come from how each vector is built, never from an inspector.
"""

import base64
import io
import json
import struct
from pathlib import Path

from PIL import Image

OUT = Path(__file__).with_name("webp_vectors.json")


def solid(mode, size, color):
    return Image.new(mode, size, color)


def noisy(mode, size):
    """A small image with some structure so encoders do not degenerate."""
    im = Image.new(mode, size)
    px = im.load()
    for y in range(size[1]):
        for x in range(size[0]):
            v = (x * 7 + y * 13) % 256
            if mode == "RGBA":
                px[x, y] = (v, 255 - v, (x * y) % 256, 128 if x < size[0] // 2 else 255)
            else:
                px[x, y] = (v, 255 - v, (x * y) % 256)
    return im


def save(im, **kw):
    buf = io.BytesIO()
    im.save(buf, "WEBP", **kw)
    return buf.getvalue()


def chunks(data):
    """[(fourcc, payload)] of a RIFF/WEBP file (assumes it is well formed)."""
    out = []
    off = 12
    while off < len(data):
        fourcc = data[off:off + 4]
        size = struct.unpack("<I", data[off + 4:off + 8])[0]
        out.append((fourcc, data[off + 8:off + 8 + size]))
        off += 8 + size + (size & 1)
    return out


def chunk(fourcc, payload, pad=True):
    raw = fourcc + struct.pack("<I", len(payload)) + payload
    if pad and len(payload) & 1:
        raw += b"\x00"
    return raw


def riff(body, size=None):
    """RIFF container around [body]; [size] overrides the size field."""
    content = b"WEBP" + body
    return b"RIFF" + struct.pack("<I", len(content) if size is None else size) + content


def vp8x(flags, width, height):
    return chunk(
        b"VP8X",
        bytes([flags, 0, 0, 0])
        + (width - 1).to_bytes(3, "little")
        + (height - 1).to_bytes(3, "little"),
    )


# Real output of Chrome 158 (headless, Windows): OffscreenCanvas 64x48 with
# getContext('2d', {alpha: false}).convertToBlob({type: 'image/webp',
# quality: 0.86}). Shape: VP8X (ICC flag only) + ICCP (456 bytes) + VP8.
# The A8.3b inspector refused it (webp_metadata); the browser processor now
# removes the ICCP chunk (strip_icc_profile in webp_inspector.dart).
CHROME_SAMPLE_B64 = (
    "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"
    "vaUxDKXaPaAAAA=="
)

def b64(data):
    return base64.b64encode(data).decode("ascii")


def main():
    vectors = []

    def ok(name, data, w, h, note):
        vectors.append({"name": name, "note": note, "data": b64(data),
                        "expect": {"ok": True, "width": w, "height": h}})

    def bad(name, data, code, note):
        vectors.append({"name": name, "note": note, "data": b64(data),
                        "expect": {"ok": False, "error": code}})

    # --- valid files --------------------------------------------------------
    vp8_file = save(noisy("RGB", (64, 48)), quality=80)
    assert [c[0] for c in chunks(vp8_file)] == [b"VP8 "], chunks(vp8_file)
    vp8_payload = chunks(vp8_file)[0][1]
    ok("vp8_simple", vp8_file, 64, 48, "lossy, simple format (one VP8 chunk)")

    vp8l_file = save(noisy("RGB", (33, 17)), lossless=True)
    assert [c[0] for c in chunks(vp8l_file)] == [b"VP8L"], chunks(vp8l_file)
    ok("vp8l_simple", vp8l_file, 33, 17, "lossless, simple format (one VP8L chunk)")

    alpha_file = save(noisy("RGBA", (40, 30)), quality=80)
    alpha_chunks = [c[0] for c in chunks(alpha_file)]
    assert alpha_chunks == [b"VP8X", b"ALPH", b"VP8 "], alpha_chunks
    ok("vp8x_alpha", alpha_file, 40, 30, "extended: VP8X (alpha flag) + ALPH + VP8")

    ok("vp8x_plain", riff(vp8x(0x00, 64, 48) + chunk(b"VP8 ", vp8_payload)), 64, 48,
       "extended container without any flag around the VP8 frame")

    odd_payload = vp8_payload if len(vp8_payload) & 1 else vp8_payload + b"\x00"
    ok("odd_chunk_padded", riff(chunk(b"VP8 ", odd_payload)), 64, 48,
       "odd-sized VP8 chunk followed by its padding byte")

    # --- metadata / animation ----------------------------------------------
    exif = b"Exif\x00\x00" + b"MM\x00\x2a\x00\x00\x00\x08\x00\x00"
    bad("exif", save(noisy("RGB", (64, 48)), quality=80, exif=exif),
        "webp_metadata", "EXIF chunk (VP8X EXIF flag)")
    xmp = b'<x:xmpmeta xmlns:x="adobe:ns:meta/"></x:xmpmeta>'
    bad("xmp", save(noisy("RGB", (64, 48)), quality=80, xmp=xmp),
        "webp_metadata", "XMP chunk (VP8X XMP flag)")
    icc = Image.new("RGB", (1, 1)).info.get("icc_profile") or bytes(128)
    bad("iccp", save(noisy("RGB", (64, 48)), quality=80, icc_profile=icc),
        "webp_metadata", "ICCP chunk (VP8X ICC flag)")
    bad("exif_chunk_no_flag",
        riff(vp8x(0x00, 64, 48) + chunk(b"VP8 ", vp8_payload) + chunk(b"EXIF", exif)),
        "webp_metadata", "EXIF chunk while the VP8X flag says none")
    bad("exif_flag_no_chunk", riff(vp8x(0x08, 64, 48) + chunk(b"VP8 ", vp8_payload)),
        "webp_metadata", "VP8X EXIF flag without a chunk")

    frames = [solid("RGB", (16, 16), (255, 0, 0)), solid("RGB", (16, 16), (0, 0, 255))]
    anim_buf = io.BytesIO()
    frames[0].save(anim_buf, "WEBP", save_all=True, append_images=frames[1:], duration=100)
    anim = anim_buf.getvalue()
    assert b"ANIM" in [c[0] for c in chunks(anim)]
    bad("animated", anim, "webp_animated", "ANIM + ANMF chunks (VP8X animation flag)")
    bad("anim_flag_only", riff(vp8x(0x02, 64, 48) + chunk(b"VP8 ", vp8_payload)),
        "webp_animated", "VP8X animation flag without ANIM")

    # --- what Chrome really produces ----------------------------------------
    chrome = base64.b64decode("".join(CHROME_SAMPLE_B64))
    chrome_chunks = chunks(chrome)
    assert [c[0] for c in chrome_chunks] == [b"VP8X", b"ICCP", b"VP8 "], chrome_chunks
    assert chrome_chunks[0][1][0] == 0x20
    bad("chrome_canvas_iccp", chrome, "webp_metadata",
        "real Chrome canvas output: VP8X (ICC flag) + ICCP + VP8; the server "
        "still refuses it, the browser processor strips ICCP first")
    chrome_vp8 = chrome_chunks[2][1]
    chrome_icc = chrome_chunks[1][1]

    # --- structure ---------------------------------------------------------
    bad("riff_size_too_big", riff(chunk(b"VP8 ", vp8_payload), size=len(vp8_file) - 8 + 2),
        "invalid_webp", "RIFF size field larger than the file")
    bad("riff_size_too_small", riff(chunk(b"VP8 ", vp8_payload), size=len(vp8_file) - 8 - 2),
        "invalid_webp", "RIFF size field smaller than the file")
    bad("polyglot_trailing", vp8_file + b"<html><script>alert(1)</script></html>",
        "invalid_webp", "valid WebP followed by extra bytes (RIFF size unchanged)")
    tail = b"<html><script>alert(1)</script></html>!!"
    bad("polyglot_in_riff", riff(chunk(b"VP8 ", vp8_payload) + tail),
        "invalid_webp", "extra bytes inside the RIFF size (not a chunk)")
    bad("unknown_chunk",
        riff(vp8x(0x00, 64, 48) + chunk(b"VP8 ", vp8_payload) + chunk(b"ABCD", b"\x01\x02")),
        "invalid_webp", "unknown chunk after the image")
    bad("wrong_dimensions", riff(vp8x(0x00, 63, 48) + chunk(b"VP8 ", vp8_payload)),
        "invalid_webp", "VP8X canvas width differs from the VP8 frame")
    bad("two_frames",
        riff(vp8x(0x00, 64, 48) + chunk(b"VP8 ", vp8_payload) + chunk(b"VP8 ", vp8_payload)),
        "invalid_webp", "two image chunks")
    bad("missing_padding", riff(chunk(b"VP8 ", odd_payload, pad=False)),
        "invalid_webp", "odd-sized chunk without its padding byte")
    bad("truncated", vp8_file[:-10], "invalid_webp", "file cut short")
    bad("not_riff", b"\x89PNG\r\n\x1a\n" + bytes(32), "invalid_webp", "PNG signature")
    bad("empty", b"", "invalid_webp", "no bytes")
    broken_start = bytearray(vp8_payload)
    broken_start[3:6] = b"\x00\x00\x00"
    bad("vp8_bad_start_code", riff(chunk(b"VP8 ", bytes(broken_start))),
        "invalid_webp", "VP8 frame without the 9d 01 2a start code")
    interframe = bytearray(vp8_payload)
    interframe[0] |= 0x01
    bad("vp8_not_keyframe", riff(chunk(b"VP8 ", bytes(interframe))),
        "invalid_webp", "VP8 frame tag says inter frame")
    vp8l_payload = bytearray(chunks(vp8l_file)[0][1])
    vp8l_payload[0] = 0x2e
    bad("vp8l_bad_signature", riff(chunk(b"VP8L", bytes(vp8l_payload))),
        "invalid_webp", "VP8L without the 0x2f signature")
    bad("alph_with_vp8l",
        riff(vp8x(0x10, 33, 17) + chunk(b"ALPH", b"\x00\x00")
             + chunk(b"VP8L", chunks(vp8l_file)[0][1])),
        "invalid_webp", "ALPH chunk before a lossless frame")
    bad("vp8x_reserved_bits", riff(vp8x(0x01, 64, 48) + chunk(b"VP8 ", vp8_payload)),
        "invalid_webp", "VP8X reserved flag bit set")

    # --- upload pair rules (full + thumb sizes) ------------------------------
    mib = 1024 * 1024
    pair_cases = [
        {"name": "landscape_ok", "full": [1600, 1067], "thumb": [480, 320],
         "bytes_full": 900000, "bytes_thumb": 60000, "expect": None},
        {"name": "portrait_ok", "full": [1000, 1500], "thumb": [320, 480],
         "bytes_full": 500000, "bytes_thumb": 40000, "expect": None},
        {"name": "thumb_rounding_tolerance", "full": [1600, 1067], "thumb": [480, 321],
         "bytes_full": 1, "bytes_thumb": 1, "expect": None},
        {"name": "square_min", "full": [1000, 1000], "thumb": [480, 480],
         "bytes_full": 1, "bytes_thumb": 1, "expect": None},
        {"name": "full_too_small", "full": [999, 600], "thumb": [480, 288],
         "bytes_full": 1, "bytes_thumb": 1, "expect": "invalid_dimensions"},
        {"name": "full_too_big", "full": [1601, 900], "thumb": [480, 270],
         "bytes_full": 1, "bytes_thumb": 1, "expect": "invalid_dimensions"},
        {"name": "thumb_wrong_ratio", "full": [1600, 1067], "thumb": [480, 300],
         "bytes_full": 1, "bytes_thumb": 1, "expect": "thumb_mismatch"},
        {"name": "thumb_wrong_long_side", "full": [1600, 1000], "thumb": [400, 250],
         "bytes_full": 1, "bytes_thumb": 1, "expect": "thumb_mismatch"},
        {"name": "thumb_rotated", "full": [1600, 1000], "thumb": [300, 480],
         "bytes_full": 1, "bytes_thumb": 1, "expect": "thumb_mismatch"},
        {"name": "full_bytes_over", "full": [1600, 1000], "thumb": [480, 300],
         "bytes_full": 3 * mib + 1, "bytes_thumb": 1, "expect": "file_too_large"},
        {"name": "thumb_bytes_over", "full": [1600, 1000], "thumb": [480, 300],
         "bytes_full": 1, "bytes_thumb": 400 * 1024 + 1, "expect": "file_too_large"},
        {"name": "full_bytes_max", "full": [1600, 1000], "thumb": [480, 300],
         "bytes_full": 3 * mib, "bytes_thumb": 400 * 1024, "expect": None},
        {"name": "zero_bytes", "full": [1600, 1000], "thumb": [480, 300],
         "bytes_full": 0, "bytes_thumb": 1, "expect": "invalid_webp"},
    ]

    # --- client-side ICC removal (Dart strip_icc_profile only) ---------------
    # "expect" is what inspectWebp says about the bytes AFTER the strip.
    strip_cases = []

    def strip_ok(name, data, w, h, note):
        strip_cases.append({"name": name, "note": note, "data": b64(data),
                            "expect": {"ok": True, "width": w, "height": h}})

    def strip_bad(name, data, code, note):
        strip_cases.append({"name": name, "note": note, "data": b64(data),
                            "expect": {"ok": False, "error": code}})

    strip_ok("chrome_canvas_iccp", chrome, 64, 48,
             "real Chrome output becomes a plain VP8 file")
    odd_icc = chrome_icc + b"\x00"  # 457 bytes: odd size, padded by chunk()
    assert len(odd_icc) & 1
    strip_ok("iccp_odd_size_padded",
             riff(vp8x(0x20, 64, 48) + chunk(b"ICCP", odd_icc) + chunk(b"VP8 ", vp8_payload)),
             64, 48, "ICCP chunk of odd size (with its padding byte)")
    strip_ok("iccp_odd_vp8_size",
             riff(vp8x(0x20, 64, 48) + chunk(b"ICCP", chrome_icc) + chunk(b"VP8 ", odd_payload)),
             64, 48, "ICCP + odd-sized VP8 chunk (padding at the end)")
    alpha_payloads = [c for c in chunks(alpha_file)]
    strip_ok("iccp_with_alpha",
             riff(vp8x(0x30, 40, 30) + chunk(b"ICCP", chrome_icc)
                  + chunk(b"ALPH", alpha_payloads[1][1]) + chunk(b"VP8 ", alpha_payloads[2][1])),
             40, 30, "ICCP + ALPH + VP8 keeps the alpha flag and the ALPH chunk")
    strip_ok("iccp_lossless",
             riff(vp8x(0x20, 33, 17) + chunk(b"ICCP", chrome_icc)
                  + chunk(b"VP8L", chunks(vp8l_file)[0][1])),
             33, 17, "ICCP + VP8L")
    strip_ok("iccp_flag_chunk_after_frame",
             riff(vp8x(0x20, 64, 48) + chunk(b"VP8 ", vp8_payload) + chunk(b"ICCP", chrome_icc)),
             64, 48, "ICCP after the frame is removed as well")
    strip_bad("iccp_plus_exif",
              riff(vp8x(0x28, 64, 48) + chunk(b"ICCP", chrome_icc)
                   + chunk(b"VP8 ", vp8_payload) + chunk(b"EXIF", exif)),
              "webp_metadata", "EXIF must survive the strip and still be refused")
    strip_bad("iccp_plus_xmp",
              riff(vp8x(0x24, 64, 48) + chunk(b"ICCP", chrome_icc)
                   + chunk(b"VP8 ", vp8_payload) + chunk(b"XMP ", xmp)),
              "webp_metadata", "XMP must survive the strip and still be refused")
    strip_bad("iccp_exif_chunk_flag_clear",
              riff(vp8x(0x20, 64, 48) + chunk(b"ICCP", chrome_icc)
                   + chunk(b"VP8 ", vp8_payload) + chunk(b"EXIF", exif)),
              "webp_metadata", "EXIF chunk without its flag is still refused")
    strip_bad("iccp_plus_animation",
              riff(vp8x(0x22, 64, 48) + chunk(b"ICCP", chrome_icc) + chunk(b"VP8 ", vp8_payload)),
              "webp_animated", "animation flag next to ICCP is still refused")
    strip_bad("iccp_unknown_chunk",
              riff(vp8x(0x20, 64, 48) + chunk(b"ICCP", chrome_icc)
                   + chunk(b"VP8 ", vp8_payload) + chunk(b"ABCD", b"\x01\x02")),
              "invalid_webp", "unknown chunk is not cleaned up")
    strip_bad("iccp_polyglot_trailing", chrome + b"<html><script>alert(1)</script></html>",
              "invalid_webp", "trailing bytes after a Chrome file are not laundered")
    strip_bad("iccp_riff_size_wrong", riff(chunk(b"VP8X", bytes([0x20, 0, 0, 0, 63, 0, 0, 47, 0, 0]))
                                           + chunk(b"ICCP", chrome_icc) + chunk(b"VP8 ", vp8_payload),
                                           size=len(chrome) - 8 + 4),
              "invalid_webp", "wrong RIFF size is not repaired")
    strip_bad("iccp_wrong_dimensions",
              riff(vp8x(0x20, 63, 48) + chunk(b"ICCP", chrome_icc) + chunk(b"VP8 ", vp8_payload)),
              "invalid_webp", "canvas size differing from the frame is still refused")
    strip_bad("iccp_two_frames",
              riff(vp8x(0x20, 64, 48) + chunk(b"ICCP", chrome_icc)
                   + chunk(b"VP8 ", vp8_payload) + chunk(b"VP8 ", vp8_payload)),
              "invalid_webp", "two frames are still refused")
    strip_bad("iccp_truncated", chrome[:-10], "invalid_webp", "truncated Chrome file")

    OUT.write_text(json.dumps({
        "version": 1,
        "about": "Shared WebP inspector + upload pair vectors (A8.3b). "
                 "Generated by make_webp_vectors.py; do not edit by hand.",
        "vectors": vectors,
        "pair_cases": pair_cases,
        "strip_cases": strip_cases,
    }, indent=1) + "\n", encoding="utf-8")
    print(f"{len(vectors)} vectors, {len(pair_cases)} pair cases, "
          f"{len(strip_cases)} strip cases -> {OUT}")


if __name__ == "__main__":
    main()
