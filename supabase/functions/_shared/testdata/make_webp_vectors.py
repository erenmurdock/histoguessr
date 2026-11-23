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

    OUT.write_text(json.dumps({
        "version": 1,
        "about": "Shared WebP inspector + upload pair vectors (A8.3b). "
                 "Generated by make_webp_vectors.py; do not edit by hand.",
        "vectors": vectors,
        "pair_cases": pair_cases,
    }, indent=1) + "\n", encoding="utf-8")
    print(f"{len(vectors)} vectors, {len(pair_cases)} pair cases -> {OUT}")


if __name__ == "__main__":
    main()
