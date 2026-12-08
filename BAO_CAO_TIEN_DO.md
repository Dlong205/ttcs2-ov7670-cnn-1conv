# Báo cáo tiến độ đề tài — Thiết kế CNN tối giản 1 lớp tích chập phát hiện đặc trưng ảnh camera trên Zynq-7020

> **MAIN BRANCH:** `/media/donglong/tools/thuc_tap_co_so_2_12_2`  
> Thư mục cũ `/media/donglong/tools/thuc_tap_co_so_2` được giữ cho dự án khác.

**Ngày tổng hợp:** 2026-12-08  
**Board:** 野火 皓月 Zynq-7020, XC7Z020-2CLG400I  
**Công cụ:** Vivado/Vitis 2020.1  
**Hướng hiện tại:** OV7670 DVP → PL → Conv 3×3 → HDMI (PL-only)

---

## 1. Tóm tắt trạng thái

| Hạng mục | Trạng thái |
|---|---|
| Môi trường board, JTAG, UART, HDMI | Đã xác định |
| Golden model + vector + feature map | Đã xong (B1) |
| RTL Conv 3×3 + testbench bit-exact | Đã xong (B2) |
| AXI wrapper + block design DMA cũ | Đã build, dừng hướng USB/UVC |
| OV7670 trên J24 → PL capture | Đã chạy, có hình |
| Preview OV7670 → HDMI | **PASS**, ảnh xám lên hình |
| OV7670 → Conv 3×3 → HDMI | Đã build + nạp, **chờ xác nhận feature map** |
| Bit-exact trên board | ✅ **PASS** — Conv checksum và Pool checksum đều đúng |
| 4 filter song song / mosaic 4 map | ✅ Đã build + nạp, **visual PASS** |
| M0–M3 + VIEW/FILTER/FREEZE | ✅ Đã build + nạp, **visual PASS** |
| So sánh ARM–PL / benchmark | ❌ Chưa làm |
| Báo cáo/slide/video demo | ❌ Chưa làm |

> **Độ trễ:** thiết kế hiện tại xử lý theo **khung** qua frame buffer, không phải pipeline một dòng. Độ trễ ước lượng **1–2 khung**; cần đo bằng LED/timestamp/quay video, chưa có số đo chính thức.

---

## 2. Phần nền tảng đã làm

### B0 — Môi trường

- Board: **XC7Z020-2CLG400I**, Linux **PetaLinux 2022.2**, kernel **5.15.0-xilinx**.
- JTAG: Digilent FT232H, OpenOCD đọc IDCODE `0x23727093`.
- UART: CH340, `/dev/ttyUSB0`, 115200 8N1.
- HDMI: framebuffer 1280×720, link tốt.
- Vivado/Vitis 2020.1 tại `/media/donglong/tools/Xilinx`.
- Ghi chú: `ticket_b0_ghi_chu_moi_truong.md`.

### B1 — Golden model

- `golden.py`: Conv2D valid 3×3, ảnh xám uint8, weight int8, bias int32, accumulator int32, shift/rounding, ReLU hoặc abs, clamp uint8.
- Vector:
  - 32×32 và 160×120.
  - Các pattern gradient, cạnh dọc/ngang/chéo, checkerboard, impulse, random.
  - Snapshot camera 640×480 `camera/captures/esp32_20261119.jpg`.
- Feature map PNG trong `feature_maps/`, `camera/feature_maps/`.
- Ghi chú: `B1_README.md`.

### B2 — RTL Conv và mô phỏng

- RTL:
  - `rtl/line_buffer.sv`: 2 dòng.
  - `rtl/window_3x3.sv`: cửa sổ 3×3.
  - `rtl/mac_3x3.sv`: MAC signed int8.
  - `rtl/post_process.sv`: bias, rounding, shift, ReLU/abs, saturate.
  - `rtl/conv_top.sv`: K filter song song, AXI-Stream in/out.
- Testbench Verilator:
  - `edge_abs`, K=4, 32×32: 0 sai lệch.
  - `gaussian_relu`, K=1, 32×32: 0 sai lệch.
  - `edge_abs`, K=4, 7×5: 0 sai lệch.
  - Có kiểm tra backpressure, `tlast`, kích thước `(W−2)×(H−2)`.
- Vivado 2020.1, `xc7z020clg400-2`, 50 MHz:
  - **1.466 LUT, 378 FF, 36 DSP, 0 BRAM**.
  - WNS **3.061 ns**, TNS 0.
- Báo cáo: `sim/reports/B2_REPORT.md`.

### B3 cũ — AXI DMA + ảnh tĩnh

- Đã viết `rtl/conv_axi.sv`: AXI-Lite cấu hình + AXI-Stream 32-bit đóng gói 4 kênh.
- Mô phỏng AXI wrapper: pass 32×32, 160×120, camera snapshot.
- Block design PS7 + AXI DMA + Conv + interconnect + clock.
- Build bitstream/XSA/ELF:
  - `artifacts/ttcs2_b3_system_wrapper.bit`
  - `artifacts/ttcs2_b3_hw.xsa`
  - `artifacts/ttcs2_b3_test.elf`
- Tài nguyên hệ thống B3 cũ: 4.747 LUT, 5.480 FF, 36 DSP, 2 BRAM.
- **Dừng hướng này** sau khi chuyển sang OV7670 PL-only. Lỗi còn gặp: UART0 route sai (EMIO/MIO), DMA DMACR reset bit; không tiếp tục vì không còn là đường chính.

---

## 3. Chuyển hướng sang OV7670 PL-only

### Quyết định

- Bỏ ESP32-S3 USB/UVC/MJPEG/V4L2/`uvcvideo`.
- OV7670 cắm trực tiếp **J24**.
- Toàn bộ đường ảnh chạy trong PL:
  - DVP capture.
  - Lấy kênh Y (grayscale).
  - Conv 3×3.
  - Frame buffer BRAM.
  - HDMI TX.
- Không dùng DDR/PS software.

### Tài liệu

- `KE_HOACH_PL_OV7670.md`: kế hoạch mới, kiến trúc, pinmap, rủi ro.
- `OV7670_J24_WIRING.md`: bảng chân nối.
- `ke_hoach_tong_the_ttcs2.md`: đã thêm ghi chú đổi hướng.

---

## 4. Pinmap OV7670 → J24

| Tín hiệu | J24 | FPGA |
|---|---:|---|
| VSYNC | 9 | W6 |
| HREF | 12 | V8 |
| PCLK | 10 | V6 |
| XCLK | 30 | T5 |
| SCL | 14 | W10 |
| SDA | 17 | V10 |
| RESET | 18 | V11 |
| PWDN | 29 | U5 |
| D0 | 19 | Y13 |
| D1 | 20 | Y12 |
| D2 | 21 | Y6 |
| D3 | 22 | Y7 |
| D4 | 23 | Y8 |
| D5 | 24 | Y9 |
| D6 | 25 | Y11 |
| D7 | 26 | W11 |
| VCC | 5/6 | 3,3 V |
| GND | 3/4/15/16/27/28/39/40 | GND |

Lưu ý:
- J24-1/2: 5 V.
- J24-7/8: 1,8 V.
- J24-11/W8, J24-13/W9: UART.
- XCLK T5 chỉ nối nếu module không có oscillator.
- Kiểm tra I/O OV7670 2,8 V hay 3,3 V.

---

## 5. OV7670 preview — đã chạy

### File

- `rtl/ov7670_init_top.sv`: SCCB master, address 0x42, startup/reset, ghi mỗi register 2 lần.
- `rtl/ov7670_vga_yuv422.mem`: 157 register OV7670 VGA YUV422, sinh từ bảng default của Linux `ov7670.c`.
- `rtl/ov7670_preview_top.sv`:
  - Clock 50 MHz N18.
  - XCLK 25 MHz ra T5.
  - Capture DVP trên PCLK.
  - Lấy Y (YUV422), downsample 2×2 → 320×240.
  - Double buffer BRAM.
  - HDMI 640×480p60 qua `rgb2dvi`.
- `hw/vivado/ov7670_preview.xdc`.
- `hw/vivado/build_ov7670_preview.tcl`.
- `hw/vivado/program_ov7670_preview.tcl`.

### Kết quả

- Bitstream: `artifacts/ov7670_preview.bit`.
- Tài nguyên: **376 LUT, 352 FF, 48 BRAM, 0 DSP**, timing đạt.
- Đã nạp và **ảnh camera lên HDMI**.
- Ảnh là **grayscale** vì chỉ lấy kênh Y — đúng thiết kế cho Conv.
- LED:
  - LED0 heartbeat.
  - LED1 SCCB init done.
  - LED2 frame valid.
  - LED3 ≥ 2 frame.

---

## 6. OV7670 → Conv 3×3 → HDMI

### File

- `rtl/ov7670_conv_top.sv`:
  - Dùng lại capture 320×240.
  - Đọc frame capture từ BRAM ở clock 50 MHz.
  - Feed `conv_top` K=4.
  - Weight hardcode: Sobel X, Sobel Y, Laplacian, Gaussian.
  - Bias 0, shift 3, mode abs.
  - Ghi kênh 0 vào feature BRAM 318×238.
  - HDMI hiển thị feature map 2× trong 640×480.
- `hw/vivado/build_ov7670_conv.tcl`.
- `hw/vivado/program_ov7670_conv.tcl`.

### Kết quả build

- Bitstream: `artifacts/ov7670_conv.bit`.
- Tài nguyên: **1.116 LUT, 680 FF, 96 BRAM, 9 DSP**, timing đạt.
- Đã nạp bitstream lên board.
- **Chưa có xác nhận hình feature map từ người dùng** tại thời điểm tổng hợp báo cáo.

### Lưu ý kỹ thuật

- Vivado ban đầu không infer BRAM cho feature map do array nằm trong block async reset → đã tách write port ra block clock riêng.
- Frame capture ban đầu bị tổng hợp thành distributed RAM → đã tách read port đồng bộ `frame0_q/frame1_q`.
- Chỉ kênh 0 được dùng ở output, nên synthesis đã prune filter 1–3; resource còn 9 DSP. Muốn hiển thị 4 feature map cần dùng cả 4 kênh/mosaic, khi đó sẽ dùng đủ 36 DSP.

---

## 6b. Bản 4 kênh + chế độ xem (đã build)

File:

- `rtl/ov7670_modes_top.sv`
- `rtl/button_debounce.sv`
- `hw/vivado/ov7670_modes.xdc`
- `hw/vivado/build_ov7670_modes.tcl`
- `hw/vivado/program_ov7670_modes.tcl`
- Bitstream: `artifacts/ov7670_modes.bit`

Chức năng:

- 4 filter: Sobel X, Sobel Y, Laplacian, Gaussian.
- **Max-pool 2×2** sau Conv: 318×238 → 159×119.
- Feature map lưu **160×120 × 4 kênh, 32-bit** để vừa BRAM.
- M0: ảnh xám trước Conv.
- M1: trái ảnh vào, phải filter đang chọn.
- M2: filter đang chọn toàn khung.
- M3: mosaic 2×2 của 4 filter.
- Nút:
  - PL_KEY2/G20: VIEW.
  - PL_KEY3/H15: FILTER.
  - PL_KEY4/G15: FREEZE.
- LED0 heartbeat, LED1 cfg_done, LED2 feat_valid, LED3 freeze.

Tài nguyên bản modes:

- **2.748 LUT, 959 FF, 136 BRAM, 38 DSP**, timing đạt.
- BRAM dùng **136/140 (97,1%)** — rất sát trần; không còn chỗ cho thêm buffer lớn.
- 38 DSP gồm 36 DSP cho 4 filter + 2 DSP cho tính địa chỉ.
- Max-pool 2×2 thêm vào; line buffer dùng LUTRAM (456 LUT as Distributed RAM).

Trạng thái: **đã build và đã nạp bản CNN tối giản**; chờ kiểm tra hình M0–M3 trên màn hình.

---

## 6c. Checksum test trên board — PASS

Mục tiêu: xác nhận **Conv + Max-pool bit-exact trên phần cứng**, không chỉ trên Verilator.

- Ảnh test 320×240 sinh trong PL:
  `pixel = (x*7 + y*13 + ((x>>3) ^ (y>>4))*17) & 0xFF`
- Feed qua đúng `conv_top` K=4 + `maxpool_2x2`.
- Tính 2 checksum:
  - **Conv output** 318×238×4.
  - **Pool output** 159×119×4.
- Giá trị golden:
  - `CONV_CHECKSUM = 0xDFC43CE5`
  - `POOL_CHECKSUM = 0x748EAB5F`
- Đã mô phỏng Verilator: **PASS cả 2 checksum**.
- Đã nạp board và **LED báo PASS cả 2 checksum**.
- Bitstream test: `artifacts/ov7670_checksum.bit`.
- LED:
  - LED0 heartbeat.
  - LED1 done.
  - LED2 Conv checksum pass.
  - LED3 Pool checksum pass.

---

## 7. Những gì chưa làm

1. Xác nhận feature map sau Conv trên HDMI.
2. Mở 4 filter song song + mosaic 4 feature map.
3. Chọn/hiển thị kênh (Sobel X/Y, Laplacian, Gaussian) bằng nút/LED.
4. Đo tài nguyên/timing cho bản 4 kênh.
5. So sánh ARM–PL (nếu vẫn dùng Linux) hoặc benchmark phần mềm.
6. Báo cáo, slide, video demo.
7. Tối ưu ảnh: orientation, AEC/AGC, độ sáng.

---

## 8. Kết luận

- Phần **camera OV7670 → PL → HDMI** đã chạy thực tế, ảnh xám lên hình.
- Phần **Conv 3×3** đã tích hợp vào PL, build và nạp thành công; cần xác nhận feature map trên màn hình.
- Hướng PL-only phù hợp với yêu cầu, không còn phụ thuộc USB/UVC/Linux camera.
- Bước tiếp theo nên làm: xác nhận feature map, sau đó mở 4 kênh và chụp ảnh kết quả cho báo cáo.

---

## 9. Các nút và chế độ xem dự kiến

| Chế độ | Hiển thị | Mục đích |
|---|---|---|
| M0 | Ảnh xám toàn khung trước Conv | Kiểm tra camera |
| M1 | Chia đôi: trái ảnh vào, phải filter đang chọn | Before/after cho báo cáo |
| M2 | Filter đang chọn, toàn khung | Xem chi tiết |
| M3 | Mosaic 2×2 của 4 filter | Chứng minh nhiều đặc trưng của cùng một lớp Conv |

Nút dự kiến:

- **PL_KEY1/G19**: reset (`rst_n`).
- **PL_KEY2/G20**: `VIEW` — M0 → M1 → M2 → M3.
- **PL_KEY3/H15**: `FILTER` — Sobel X → Sobel Y → Laplacian → Gaussian.
- **PL_KEY4/G15**: `FREEZE` — đóng băng khung để chụp snapshot.

Ghi chú:

- Nút cần debounce + đồng bộ; giả định active-low, sẽ kiểm tra lại trên board.
- Nếu thiếu BRAM cho 4 map 318×238, lưu feature map ở **160×120** (lấy mẫu thưa 1/2 khi ghi) và mosaic 2×2; như vậy 4 map chỉ tốn ~76,8 KB.
- Bản 4 kênh phải dùng đủ 4 byte output của `conv_top`, không được chỉ lấy kênh 0; khi đó tài nguyên đúng khoảng **36 DSP**.

---

## 10. Các điểm cần sửa trong báo cáo

1. **Độ trễ:** ghi đúng là xử lý theo khung qua frame buffer, độ trễ cỡ **1–2 khung**, đo thực tế sau.
2. **Bit-exact:** đã có checksum test chạy trên board và PASS cả Conv + Pool; có thể khẳng định bit-exact trên phần cứng cho ảnh test cố định.
3. **Tài nguyên:** không dùng số 9 DSP của bản prune kênh 0; số báo cáo phải lấy từ bản 4 kênh (~36 DSP).
4. **Hướng cũ:** giữ ESP32/UVC/AXI DMA như **kết quả âm**: thiếu `uvcvideo`, lỗi DMA, UART route sai; dừng để chuyển sang PL-only.
5. **ARM–PL:** chạy C trên PetaLinux với ảnh 320×240, đo thời gian; so với PL 50 MHz (lý thuyết 76.800 pixel ≈ 1,5 ms, nhưng phải đo thật).
6. **Lật ảnh:** kiểm tra thanh ghi **MVFP (0x1E)** của OV7670; bit mirror/vflip để chỉnh ảnh đúng chiều.

