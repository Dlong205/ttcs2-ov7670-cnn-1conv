"""Integer reference model for the project's single 3x3 Conv2D layer.

The input is one grayscale image (H, W), and weights are K signed INT8
3x3 kernels. The result has shape (K, H-2, W-2), with no padding.
"""

from __future__ import annotations

from typing import Literal

import numpy as np


PostProcess = Literal["relu", "abs"]


def conv3x3_int8(
    image: np.ndarray,
    weights: np.ndarray,
    bias: np.ndarray | None = None,
    shift: int = 1,
    mode: PostProcess = "relu",
) -> np.ndarray:
    """Apply K valid 3x3 INT8 filters to an 8-bit grayscale image.

    Arithmetic follows ``ke_hoach_tong_the_ttcs2.md``:

        acc[k] = sum(weights[k] * window) + bias[k]
        scaled = (acc + (1 << (shift - 1))) >> shift
        result = clamp(ReLU(scaled) or abs(scaled), 0, 255)

    The positive rounding offset and signed arithmetic right shift implement
    the plan's round-half-up rule. Accumulation uses int64, then checks that
    every accumulator fits the intended signed 32-bit hardware value.

    Args:
        image: Grayscale array with shape ``(height, width)`` and values 0..255.
        weights: Signed integer array with shape ``(K, 3, 3)`` or ``(3, 3)``.
        bias: Optional signed integer vector with one value per filter.
        shift: Right shift from 1 through 31.
        mode: ``"relu"`` or ``"abs"`` post-processing shared by all filters.

    Returns:
        ``uint8`` array with shape ``(K, height-2, width-2)``.
    """

    pixels = np.asarray(image)
    if pixels.ndim != 2:
        raise ValueError(f"image must be a 2D grayscale array; got {pixels.shape}")
    if not np.issubdtype(pixels.dtype, np.integer):
        raise TypeError("image values must be integers in the range 0..255")
    if pixels.size == 0 or int(pixels.min()) < 0 or int(pixels.max()) > 255:
        raise ValueError("image values must be in the range 0..255")
    if pixels.shape[0] < 3 or pixels.shape[1] < 3:
        raise ValueError("image must be at least 3x3")

    coeffs = np.asarray(weights)
    if coeffs.ndim == 2:
        coeffs = coeffs[np.newaxis, ...]
    if coeffs.ndim != 3 or coeffs.shape[1:] != (3, 3):
        raise ValueError(f"weights must have shape (K, 3, 3); got {coeffs.shape}")
    if not np.issubdtype(coeffs.dtype, np.integer):
        raise TypeError("weights must be signed integer values")
    if coeffs.size == 0 or int(coeffs.min()) < -128 or int(coeffs.max()) > 127:
        raise ValueError("weights must fit signed INT8 (-128..127)")
    coeffs = coeffs.astype(np.int64, copy=False)

    filter_count = coeffs.shape[0]
    if bias is None:
        biases = np.zeros(filter_count, dtype=np.int64)
    else:
        biases = np.asarray(bias)
        if biases.shape != (filter_count,):
            raise ValueError(f"bias must have shape ({filter_count},); got {biases.shape}")
        if not np.issubdtype(biases.dtype, np.integer):
            raise TypeError("bias values must be integers")
        if biases.size and (
            int(biases.min()) < -(1 << 31) or int(biases.max()) > (1 << 31) - 1
        ):
            raise ValueError("bias values must fit signed 32-bit integers")
        biases = biases.astype(np.int64, copy=False)

    if not isinstance(shift, (int, np.integer)) or not 1 <= int(shift) <= 31:
        raise ValueError("shift must be an integer in the range 1..31")
    if mode not in ("relu", "abs"):
        raise ValueError("mode must be 'relu' or 'abs'")

    height, width = pixels.shape
    out_height, out_width = height - 2, width - 2
    accum = np.zeros((filter_count, out_height, out_width), dtype=np.int64)
    pixels_i64 = pixels.astype(np.int64, copy=False)

    for row in range(3):
        for col in range(3):
            window = pixels_i64[row : row + out_height, col : col + out_width]
            accum += coeffs[:, row, col, np.newaxis, np.newaxis] * window[np.newaxis, :, :]
    accum += biases[:, np.newaxis, np.newaxis]

    if np.any(accum < -(1 << 31)) or np.any(accum > (1 << 31) - 1):
        raise OverflowError("accumulator does not fit the signed 32-bit hardware range")

    scaled = (accum + (1 << (int(shift) - 1))) >> int(shift)
    if mode == "relu":
        processed = np.maximum(scaled, 0)
    else:
        processed = np.abs(scaled)

    return np.clip(processed, 0, 255).astype(np.uint8)

