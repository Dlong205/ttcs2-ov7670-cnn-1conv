#!/usr/bin/env bash
set -euo pipefail

project_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$project_root"

python3 generate_vectors.py --width 32 --height 32 --output-dir .
python3 generate_vectors.py --width 160 --height 120 --output-dir sim/vectors_160x120
python3 generate_vectors.py --width 160 --height 120 --output-dir camera \
    --camera-image camera/captures/esp32_20261119.jpg
verilator --binary --timing --top-module tb_conv_axi -Wno-fatal \
    --Mdir sim/obj_dir_b3 \
    rtl/line_buffer.sv rtl/window_3x3.sv rtl/mac_3x3.sv \
    rtl/post_process.sv rtl/conv_top.sv rtl/conv_axi.sv sim/tb_conv_axi.sv
./sim/obj_dir_b3/Vtb_conv_axi
