#!/usr/bin/env python3
"""Embed the captured and resized Zynq UVC snapshot in the standalone test."""

from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / "camera" / "vectors" / "inputs" / "camera_frame.hex"
OUTPUT = Path(__file__).resolve().parent / "src" / "camera_frame.h"
WIDTH = 160
HEIGHT = 120


def main() -> None:
    pixels = [int(line, 16) for line in SOURCE.read_text(encoding="ascii").splitlines()]
    if len(pixels) != WIDTH * HEIGHT:
        raise SystemExit(f"expected {WIDTH * HEIGHT} pixels, found {len(pixels)} in {SOURCE}")
    values = ", ".join(f"0x{value:02x}" for value in pixels)
    lines = [values[i : i + 16 * 6] for i in range(0, len(values), 16 * 6)]
    body = ",\n    ".join(line.rstrip(", ") for line in lines)
    OUTPUT.write_text(
        "#ifndef TTCS2_CAMERA_FRAME_H\n"
        "#define TTCS2_CAMERA_FRAME_H\n"
        "#include <stdint.h>\n"
        "static const uint8_t camera_frame_data[160U * 120U] = {\n    "
        + body
        + "\n};\n#endif\n",
        encoding="ascii",
    )
    print(f"Wrote {OUTPUT} ({len(pixels)} grayscale pixels)")


if __name__ == "__main__":
    main()
