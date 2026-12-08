#!/usr/bin/env bash
set -euo pipefail

project_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$project_root"

python3 generate_vectors.py --width 7 --height 5 --output-dir sim/vectors_7x5
verilator --binary --timing --top-module tb_conv_top -Wno-fatal \
    --Mdir sim/obj_dir \
    rtl/line_buffer.sv rtl/window_3x3.sv rtl/mac_3x3.sv \
    rtl/post_process.sv rtl/conv_top.sv sim/tb_conv_top.sv
./sim/obj_dir/Vtb_conv_top
