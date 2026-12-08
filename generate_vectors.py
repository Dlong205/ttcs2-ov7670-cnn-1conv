"""Generate deterministic B1 inputs, expected Conv outputs, and figures."""

from __future__ import annotations

import argparse
import json
from pathlib import Path

import matplotlib

matplotlib.use("Agg")
import matplotlib.pyplot as plt
import numpy as np
from PIL import Image

from golden import conv3x3_int8


ROOT = Path(__file__).resolve().parent
EDGE_KERNELS = {
    "sobel_x": [[-1, 0, 1], [-2, 0, 2], [-1, 0, 1]],
    "sobel_y": [[-1, -2, -1], [0, 0, 0], [1, 2, 1]],
    "laplacian": [[0, -1, 0], [-1, 4, -1], [0, -1, 0]],
    "prewitt_x": [[-1, 0, 1], [-1, 0, 1], [-1, 0, 1]],
}
GAUSSIAN_KERNEL = {"gaussian": [[1, 2, 1], [2, 4, 2], [1, 2, 1]]}


def make_patterns(width: int, height: int) -> dict[str, np.ndarray]:
    """Create repeatable grayscale patterns that expose common edge cases."""

    x = np.linspace(0, 255, width, dtype=np.uint8)
    y = np.linspace(0, 255, height, dtype=np.uint8)
    xx, yy = np.meshgrid(np.arange(width), np.arange(height))
    patterns = {
        "gradient_x": np.tile(x, (height, 1)),
        "gradient_y": np.tile(y[:, np.newaxis], (1, width)),
        "vertical_edge": np.where(xx < width // 2, 0, 255).astype(np.uint8),
        "horizontal_edge": np.where(yy < height // 2, 0, 255).astype(np.uint8),
        "diagonal_edge": np.where(xx * height >= yy * width, 255, 0).astype(np.uint8),
        "checkerboard": (((xx // 4 + yy // 4) & 1) * 255).astype(np.uint8),
        "impulse": np.zeros((height, width), dtype=np.uint8),
    }
    patterns["impulse"][height // 2, width // 2] = 255
    patterns["random_seed_20261119"] = np.random.default_rng(20261119).integers(
        0, 256, size=(height, width), dtype=np.uint8
    )
    return patterns


def read_camera_image(path: Path, width: int, height: int) -> np.ndarray:
    """Load a camera still and convert it to the model's grayscale input size."""

    with Image.open(path) as image:
        image = image.convert("L")
        # Pillow before 9.1 exposes BOX directly on Image instead of the
        # Image.Resampling namespace.
        resampling = getattr(Image, "Resampling", Image)
        image = image.resize((width, height), resample=resampling.BOX)
        return np.asarray(image, dtype=np.uint8)


def write_input_hex(path: Path, image: np.ndarray) -> None:
    path.write_text("".join(f"{int(value):02X}\n" for value in image.flat), encoding="ascii")


def write_weights_hex(path: Path, weights: np.ndarray) -> None:
    # Filter-major, then 3x3 row-major. INT8 negatives use two's-complement bytes.
    values = np.asarray(weights, dtype=np.int16).reshape(-1)
    path.write_text("".join(f"{int(value) & 0xFF:02X}\n" for value in values), encoding="ascii")


def write_bias_hex(path: Path, bias: np.ndarray) -> None:
    # One signed 32-bit word per line, shown as an 8-digit two's-complement value.
    lines = [f"{int(value) & 0xFFFFFFFF:08X}\n" for value in bias]
    path.write_text("".join(lines), encoding="ascii")


def write_output_hex(path: Path, output: np.ndarray) -> None:
    # Output pixels are row-major; each line packs channel 0 first, then channel 1...
    filters, height, width = output.shape
    lines = []
    for row in range(height):
        for col in range(width):
            lines.append("".join(f"{int(output[k, row, col]):02X}" for k in range(filters)))
    path.write_text("\n".join(lines) + "\n", encoding="ascii")


def save_figure(
    path: Path,
    image: np.ndarray,
    output: np.ndarray,
    labels: list[str],
    sample_name: str,
    bank_name: str,
    mode: str,
    shift: int,
) -> None:
    columns = output.shape[0] + 1
    fig, axes = plt.subplots(1, columns, figsize=(3.0 * columns, 3.4), squeeze=False)
    axes = axes[0]
    axes[0].imshow(image, cmap="gray", vmin=0, vmax=255, interpolation="nearest")
    axes[0].set_title("Input grayscale")
    axes[0].set_xlabel(f"{image.shape[1]}×{image.shape[0]}")
    axes[0].set_xticks([])
    axes[0].set_yticks([])
    for index, label in enumerate(labels):
        axes[index + 1].imshow(
            output[index], cmap="gray", vmin=0, vmax=255, interpolation="nearest"
        )
        axes[index + 1].set_title(label)
        axes[index + 1].set_xlabel(f"{output.shape[2]}×{output.shape[1]}")
        axes[index + 1].set_xticks([])
        axes[index + 1].set_yticks([])
    fig.suptitle(f"{sample_name} · {bank_name} · {mode} · shift={shift}")
    fig.tight_layout()
    fig.savefig(path, dpi=150, bbox_inches="tight")
    plt.close(fig)


def generate_bank(
    root: Path,
    name: str,
    kernels: dict[str, list[list[int]]],
    mode: str,
    shift: int,
    patterns: dict[str, np.ndarray],
) -> None:
    bank_dir = root / "vectors" / name
    output_dir = bank_dir / "outputs"
    figure_dir = root / "feature_maps" / name
    output_dir.mkdir(parents=True, exist_ok=True)
    figure_dir.mkdir(parents=True, exist_ok=True)

    labels = list(kernels)
    weights = np.asarray(list(kernels.values()), dtype=np.int8)
    biases = np.zeros(len(labels), dtype=np.int32)
    write_weights_hex(bank_dir / "weights.hex", weights)
    write_bias_hex(bank_dir / "bias.hex", biases)

    metadata = {
        "bank": name,
        "input_width": int(next(iter(patterns.values())).shape[1]),
        "input_height": int(next(iter(patterns.values())).shape[0]),
        "filters": labels,
        "input_dtype": "uint8 grayscale",
        "input_layout": "one pixel per line, row-major",
        "weight_dtype": "signed int8 two's-complement",
        "weight_layout": "filter-major, then 3x3 row-major; one byte per line",
        "bias_dtype": "signed int32 two's-complement",
        "bias_layout": "one 8-digit word per line",
        "mode": mode,
        "shift": shift,
        "rounding": "(acc + (1 << (shift-1))) arithmetic-right-shifted by shift",
        "output_dtype": "uint8",
        "output_shape": "(K, height-2, width-2)",
        "output_layout": "row-major valid pixels; one line per pixel; channel 0 first, K bytes packed",
        "bias": [int(value) for value in biases],
    }
    (bank_dir / "metadata.json").write_text(
        json.dumps(metadata, indent=2, ensure_ascii=False) + "\n", encoding="utf-8"
    )

    for sample_name, image in patterns.items():
        output = conv3x3_int8(image, weights, biases, shift=shift, mode=mode)
        write_output_hex(output_dir / f"{sample_name}.hex", output)
        save_figure(
            figure_dir / f"{sample_name}.png",
            image,
            output,
            labels,
            sample_name,
            name,
            mode,
            shift,
        )


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--width", type=int, default=32, help="vector image width (default: 32)")
    parser.add_argument("--height", type=int, default=32, help="vector image height (default: 32)")
    parser.add_argument(
        "--output-dir", type=Path, default=ROOT, help="project output directory (default: this folder)"
    )
    parser.add_argument(
        "--camera-image",
        type=Path,
        help="optional still image from the ESP32 UVC camera; converted to grayscale and resized",
    )
    args = parser.parse_args()
    if args.width < 3 or args.height < 3:
        parser.error("width and height must both be at least 3")

    root = args.output_dir.resolve()
    patterns = make_patterns(args.width, args.height)
    input_dir = root / "vectors" / "inputs"
    input_dir.mkdir(parents=True, exist_ok=True)
    for sample_name, image in patterns.items():
        write_input_hex(input_dir / f"{sample_name}.hex", image)
        Image.fromarray(image, mode="L").save(input_dir / f"{sample_name}.pgm")

    if args.camera_image:
        camera_image = read_camera_image(args.camera_image, args.width, args.height)
        patterns["camera_frame"] = camera_image
        write_input_hex(input_dir / "camera_frame.hex", camera_image)
        Image.fromarray(camera_image, mode="L").save(input_dir / "camera_frame.pgm")

    generate_bank(root, "edge_abs", EDGE_KERNELS, "abs", 3, patterns)
    generate_bank(root, "gaussian_relu", GAUSSIAN_KERNEL, "relu", 4, patterns)
    print(f"Generated {len(patterns)} input vectors at {args.width}x{args.height} in {root}")
    print(f"Feature-map figures: {root / 'feature_maps'}")


if __name__ == "__main__":
    main()

