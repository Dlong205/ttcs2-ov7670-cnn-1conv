# MAIN BRANCH — TTCS2 OV7670 PL-only

**GitHub:** `git@github.com:Dlong205/ttcs2-ov7670-cnn-1conv.git`  
**Branch chính:** `main`

Thư mục này là **nhánh chính hiện tại** của đề tài:

**Thiết kế CNN tối giản 1 lớp tích chập phát hiện đặc trưng ảnh camera trên Zynq-7020**

- Đường dẫn chính: `/media/donglong/tools/thuc_tap_co_so_2_12_2`
- Thư mục cũ `/media/donglong/tools/thuc_tap_co_so_2` được giữ cho **dự án khác**, không dùng làm nguồn chính nữa.

## Hướng hiện tại

```text
OV7670 DVP → J24 → PL capture → Conv 3×3 (4 filter)
          → ReLU/abs → Max-pool 2×2
          → feature map 159×119×4 → HDMI
```

- PL-only: không dùng ESP32-S3/UVC/MJPEG/V4L2.
- Không dùng DDR/PS software.
- HDMI 640×480p60.

## Trạng thái

| Hạng mục | Trạng thái |
|---|---|
| Golden model + vector | ✅ |
| RTL Conv 3×3 + testbench bit-exact (Verilator) | ✅ |
| OV7670 → PL → HDMI preview | ✅ ảnh xám đã lên hình |
| OV7670 → Conv 3×3 → HDMI (1 kênh) | ✅ build + nạp |
| 4 kênh + Max-pool + M0–M3 + nút | ✅ đã nạp, **visual PASS** (M0–M3, filter, freeze) |
| Bit-exact trên board | ✅ **PASS** — Conv + Pool checksum đúng |
| Benchmark ARM–PL | ❌ chưa làm |
| Báo cáo/slide/video | ❌ chưa làm |

## File chính

- `BAO_CAO_TIEN_DO.md` — báo cáo tiến độ chi tiết.
- `KE_HOACH_PL_OV7670.md` — kế hoạch PL-only.
- `OV7670_J24_WIRING.md` — pinmap và nút.
- `rtl/ov7670_modes_top.sv` — top 4 kênh + Max-pool + chế độ xem.
- `rtl/maxpool_2x2.sv` — Max-pool 2×2 cho 4 kênh.
- `rtl/ov7670_conv_top.sv` — top 1 kênh (bản trước).
- `rtl/ov7670_preview_top.sv` — preview camera.
- `rtl/ov7670_init_top.sv` — SCCB init.
- `rtl/button_debounce.sv` — debounce nút.
- `rtl/conv_top.sv` + line buffer/window/MAC/post-process.
- `hw/vivado/build_ov7670_modes.tcl` — build bản chính.
- `hw/vivado/program_ov7670_modes.tcl` — nạp JTAG.
- `hw/vivado/build_ov7670_checksum.tcl` — build test checksum.
- `hw/vivado/program_ov7670_checksum.tcl` — nạp test checksum.
- `rtl/ov7670_checksum_top.sv` — test Conv + Max-pool checksum.
- `artifacts/ov7670_modes.bit` — bitstream 4 kênh + modes.
- `artifacts/ov7670_checksum.bit` — bitstream test checksum.
- `artifacts/ov7670_conv.bit` — bitstream 1 kênh.
- `artifacts/ov7670_preview.bit` — bitstream preview.

## Nút trên bản modes

| Nút | Pin | Chức năng |
|---|---|---|
| PL_KEY1 | G19 | Reset |
| PL_KEY2 | G20 | VIEW: M0 → M1 → M2 → M3 |
| PL_KEY3 | H15 | FILTER: Sobel X/Y, Laplacian, Gaussian |
| PL_KEY4 | G15 | FREEZE |

LED: LED0 heartbeat, LED1 cfg_done, LED2 feat_valid, LED3 freeze.

## Build / nạp

```sh
# Build bản chính (4 kênh + modes)
/media/donglong/tools/Xilinx/Vivado/2020.1/bin/vivado \
  -mode batch -source hw/vivado/build_ov7670_modes.tcl

# Nạp qua JTAG (BOOT 00)
/media/donglong/tools/Xilinx/Vitis/2020.1/bin/xsct \
  hw/vivado/program_ov7670_modes.tcl
```

## Việc tiếp theo

1. Test M0–M3 trên màn hình mới.
2. Thêm checksum test ảnh tĩnh → xác nhận bit-exact trên board.
3. Benchmark C trên ARM với ảnh 320×240.
4. Chụp ảnh/video demo, hoàn thiện báo cáo/slide.
