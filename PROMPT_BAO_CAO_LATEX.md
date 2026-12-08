# Prompt cho session viết báo cáo LaTeX

Bạn là trợ lý chuyên viết báo cáo kỹ thuật LaTeX cho đồ án FPGA. Nhiệm vụ của bạn là viết báo cáo tiếng Việt cho đề tài dưới đây, dựa trên repo hiện tại. **Mẫu LaTeX sẽ được người dùng cung cấp sau**, nên trước khi có mẫu chỉ chuẩn bị nội dung, không tự ý đổi format.

---

## 0. Nguyên tắc bắt buộc

1. **Không sửa RTL, testbench, script build, bitstream.** Chỉ tạo/cập nhật thư mục `report/`.
2. **Không bịa số liệu.** Dùng đúng số trong prompt này. Chỗ chưa đo ghi rõ `TODO_MEASURE`, không tự tạo số.
3. **Đúng phạm vi:** đây là **CNN feature extractor tối giản**, gồm đúng **1 lớp Conv 3×3 + ReLU/abs + Max-pool 2×2**, đầu ra là feature map. **Không có FC/Softmax, không phân loại, không accuracy.**
4. Phân biệt rõ:
   - Đã xác nhận: camera preview lên hình; M0–M3 hoạt động; checksum Conv + Pool PASS trên board.
   - Chưa làm: benchmark ARM–PL, đo latency chính thức, đánh giá accuracy.
5. Không nói “bit-exact toàn hệ camera trên board”. Chỉ nói: **checksum test với ảnh tĩnh cố định đã PASS trên board**; phần camera được xác nhận bằng hình thực tế.
6. Văn phong học thuật, tiếng Việt; thuật ngữ tiếng Anh để trong ngoặc nếu cần.
7. Nếu thiếu template, tạo nội dung `.tex` tách section và chờ template; không compile bằng class tự bịa.

---

## 1. Thông tin đề tài

**Tên:** Thiết kế CNN tối giản 1 lớp tích chập phát hiện đặc trưng ảnh camera trên Zynq-7020

**Nền tảng:**
- Board 野火 皓月 Zynq-7020, chip **XC7Z020-2CLG400I**.
- Vivado/Vitis **2020.1**.
- PetaLinux 2022.2 / kernel 5.15.0-xilinx có sẵn trên board, nhưng **bản chính chạy PL-only**, không dùng PS software để xử lý ảnh.
- Camera **OV7670 DVP 8-bit**, cắm qua **J24**.
- HDMI **640×480p60** do PL xuất.

**Phạm vi:**
- Một lớp Conv 3×3, K=4 filter.
- Activation ReLU hoặc abs.
- Max-pool 2×2.
- 4 feature map 159×119.
- Không FC/Softmax; không phân loại.
- Mục tiêu là phát hiện đặc trưng, không phải nhận dạng lớp đối tượng.

---

## 2. Kiến trúc hệ thống

```text
OV7670 DVP 640×480 YUV422
    │  J24: PCLK/VSYNC/HREF/D0..D7/SCCB/XCLK
    ▼
PL: DVP capture → lấy kênh Y → downsample 2×2 → 320×240 grayscale
    ▼
PL: Conv 3×3, K=4 (Sobel X, Sobel Y, Laplacian, Gaussian)
    ▼
PL: bias + ReLU/abs + saturate
    ▼
PL: Max-pool 2×2 → 159×119 × 4 kênh
    ▼
PL: frame buffer BRAM → HDMI 640×480p60
```

**PL-only:**
- Không dùng DDR.
- Không dùng ESP32-S3/UVC/MJPEG/V4L2 trong bản chính.
- Nguồn clock PL: oscillator 50 MHz N18.
- HDMI dùng `rgb2dvi` (Digilent) + MMCM.

**Chế độ xem:**
- M0: ảnh xám trước Conv.
- M1: trái ảnh vào, phải feature map đang chọn.
- M2: feature map đang chọn toàn khung.
- M3: mosaic 2×2 của 4 filter.

**Nút:**
- PL_KEY1/G19: reset.
- PL_KEY2/G20: VIEW M0→M1→M2→M3.
- PL_KEY3/H15: FILTER Sobel X/Y, Laplacian, Gaussian.
- PL_KEY4/G15: FREEZE.

**LED:**
- LED0 heartbeat.
- LED1 cfg_done.
- LED2 feat_valid.
- LED3 freeze.

---

## 3. Kết quả định lượng đã có

### B2 — RTL Conv + testbench
- Verilator: 0 sai lệch cho:
  - `edge_abs`, K=4, 32×32.
  - `gaussian_relu`, K=1, 32×32.
  - `edge_abs`, K=4, 7×5.
- Có kiểm tra backpressure, `tlast`, output `(W−2)×(H−2)`.
- Vivado 2020.1, target `xc7z020clg400-2`, 50 MHz:
  - **1.466 LUT**
  - **378 FF**
  - **36 DSP**
  - **0 BRAM**
  - WNS **3.061 ns**, TNS 0.

### Preview OV7670 → HDMI
- Bitstream preview: `artifacts/ov7670_preview.bit`.
- Tài nguyên: **376 LUT, 352 FF, 48 BRAM, 0 DSP**.
- Đã nạp, camera lên hình xám; đây là xác nhận đường SCCB/DVP/HDMI.

### Bản 1 kênh (không dùng làm số liệu chính)
- Bitstream: `artifacts/ov7670_conv.bit`.
- Tài nguyên: **1.116 LUT, 680 FF, 96 BRAM, 9 DSP**.
- Chỉ dùng kênh 0 nên synthesis prune filter 1–3; **không dùng số 9 DSP để báo cáo bản 4 kênh**.

### Bản chính 4 kênh + Max-pool + modes
- Bitstream: `artifacts/ov7670_modes.bit`.
- Tài nguyên: **2.748 LUT, 959 FF, 136 BRAM, 38 DSP**.
- BRAM: **136/140 (97,1%)**.
- Timing đạt.
- 38 DSP gồm 36 DSP cho 4 filter + 2 DSP cho tính địa chỉ.
- Đã nạp; M0–M3, VIEW/FILTER/FREEZE hoạt động bình thường.

### Checksum test trên board
- Bitstream test: `artifacts/ov7670_checksum.bit`.
- Ảnh test 320×240 sinh trong PL:
  `pixel = (x*7 + y*13 + ((x>>3) ^ (y>>4))*17) & 0xFF`
- Golden checksum:
  - **Conv output 318×238×4:** `0xDFC43CE5`
  - **Pool output 159×119×4:** `0x748EAB5F`
- Verilator: PASS cả hai.
- Board: LED2 (Conv pass) và LED3 (Pool pass) đều sáng.
- Tài nguyên test: **2.334 LUT, 477 FF, 0 BRAM, 36 DSP**.
- Kết luận được phép viết: **Conv + Max-pool bit-exact trên board với ảnh test cố định**.

### Chưa có
- Benchmark ARM–PL.
- Đo latency chính thức; kiến trúc hiện tại xử lý theo khung qua frame buffer, độ trễ ước lượng **1–2 khung**, không phải “một dòng”.
- Accuracy/classification.
- Video demo chính thức.

---

## 4. Hướng cũ nên giữ như “kết quả âm”

Đã từng thử:
- ESP32-S3 + OV2640 USB UVC.
- Linux/V4L2/UVC trên Zynq.
- AXI DMA + block design PS + Conv.

Vấn đề:
- Kernel Zynq thiếu `CONFIG_USB_VIDEO_CLASS`/`uvcvideo`, không tạo node camera.
- UART0 route sai (EMIO/MIO).
- DMA DMACR reset bit không clear; app dừng ở DMA.
- Hướng này dừng để chuyển sang OV7670 PL-only.

Trong báo cáo, trình bày như **khó khăn và quyết định chuyển hướng**, không phải kết quả chính.

---

## 5. Cấu trúc báo cáo đề xuất

1. **Trang bìa** theo template.
2. **Tóm tắt / Abstract**.
3. **Chương 1 — Giới thiệu**
   - Bài toán phát hiện đặc trưng ảnh camera.
   - Vì sao chọn Zynq-7020/PL.
   - Mục tiêu, phạm vi, đóng góp.
4. **Chương 2 — Cơ sở lý thuyết**
   - Tích chập 2D, kernel 3×3, stride/padding.
   - CNN tối giản: Conv → ReLU → Max-pool.
   - Lượng tử fixed-point int8, accumulator int32, shift/rounding/saturate.
   - Giải thích “1 lớp conv” không phải “mạng 1 lớp”.
5. **Chương 3 — Thiết kế hệ thống**
   - Sơ đồ khối.
   - OV7670, SCCB, DVP, J24.
   - Capture, downsample, clock domain.
   - Conv RTL: line buffer/window/MAC/post-process.
   - Max-pool.
   - Frame buffer BRAM, HDMI.
   - M0–M3, nút, freeze.
6. **Chương 4 — Kiểm chứng**
   - Golden model.
   - Verilator bit-exact.
   - Checksum test trên board (2 checksum).
   - Kết quả camera/modes.
7. **Chương 5 — Kết quả và thảo luận**
   - Bảng tài nguyên/timing.
   - So sánh bản preview/1 kênh/4 kênh.
   - Độ trễ ước lượng.
   - Hạn chế: BRAM 97%, chưa benchmark ARM, chưa đo latency, chưa có classifier.
8. **Chương 6 — Kết luận và hướng phát triển**
   - Kết luận.
   - Hướng: GAP+FC nếu cần phân loại, DDR/VDMA nếu cần 640×480 nhiều kênh, benchmark ARM.
9. **Tài liệu tham khảo**.
10. **Phụ lục**: pinmap J24, thanh ghi, lệnh build/nạp.

---

## 6. Hình và bảng cần tạo

### Hình
- Sơ đồ hệ thống OV7670 → PL → HDMI.
- Sơ đồ CNN tối giản: Conv → ReLU/abs → Max-pool.
- Datapath RTL: line buffer → window 3×3 → 9 MAC/filter → post-process.
- Sơ đồ checksum test.
- Ảnh M0/M1/M2/M3 (dùng placeholder nếu chưa có ảnh; người dùng sẽ thêm sau).
- Sơ đồ nút/VIEW/FILTER/FREEZE.

### Bảng
- Pinmap OV7670 → J24 (đọc `OV7670_J24_WIRING.md`).
- Tài nguyên/timing B2, preview, bản 1 kênh, bản 4 kênh, checksum.
- Checksum golden + kết quả board.
- Mô tả M0–M3.
- Bảng “đã làm / chưa làm”.
- Bảng hướng cũ và lỗi.

---

## 7. Yêu cầu LaTeX

- **Chờ người dùng gửi template** (class, main.tex, thư mục style).
- Khi có template:
  - Giữ nguyên preamble/class/font của template.
  - Chỉ thêm package cần thiết: `booktabs`, `siunitx`, `graphicx`, `tikz`, `pgfplots`, `hyperref`, `caption`, `subcaption` nếu template cho phép.
  - Tạo `report/main.tex` + `report/sections/*.tex` + `report/refs.bib` + `report/figures/`.
  - Nếu template dùng XeLaTeX/LuaLaTeX cho tiếng Việt, dùng đúng engine đó; không tự đổi sang pdfLaTeX nếu làm vỡ font.
  - Compile bằng `latexmk -pdf` hoặc engine template yêu cầu; sửa lỗi đến khi ra PDF.
- Nếu chưa có template:
  - Tạo các file nội dung `.tex` tách section, dùng placeholder cho preamble.
  - Chưa compile hoặc compile bằng article tạm để kiểm tra cú pháp, nhưng không trộn vào template sau này.
- Không đưa bitstream/binary vào PDF; chỉ hình/table.

---

## 8. File nguồn cần đọc

Repo: `/media/donglong/tools/thuc_tap_co_so_2_12_2`  
GitHub: `git@github.com:Dlong205/ttcs2-ov7670-cnn-1conv.git`

Đọc các file:

- `README.md`
- `BAO_CAO_TIEN_DO.md`
- `KE_HOACH_CNN_TOI_GIAN.md`
- `KE_HOACH_PL_OV7670.md`
- `OV7670_J24_WIRING.md`
- `B1_README.md`, `B2_README.md`
- `sim/reports/B2_REPORT.md`
- `rtl/conv_top.sv`, `rtl/maxpool_2x2.sv`, `rtl/ov7670_modes_top.sv`, `rtl/ov7670_checksum_top.sv`
- `hw/vivado/out_ov7670_modes/ov7670_modes_utilization.rpt`
- `hw/vivado/out_ov7670_modes/ov7670_modes_timing.rpt`
- `hw/vivado/out_ov7670_checksum/ov7670_checksum_utilization.rpt`
- `hw/vivado/out_ov7670_checksum/ov7670_checksum_timing.rpt`

Số liệu trong prompt này là nguồn chính; nếu report log khác, ưu tiên log và ghi chú.

---

## 9. Deliverables

- `report/main.tex`
- `report/sections/01_gioi_thieu.tex` … `06_ket_luan.tex`
- `report/refs.bib`
- `report/figures/` (hình TikZ hoặc ảnh)
- `report/README.md` — cách compile
- PDF nếu template đã có
- Không sửa file ngoài `report/`

---

## 10. Câu hỏi cần hỏi người dùng nếu thiếu

1. Template LaTeX nằm ở đâu? Dùng class gì, engine nào (pdfLaTeX/XeLaTeX/LuaLaTeX)?
2. Tên trường/khoa/bộ môn, giảng viên hướng dẫn, thông tin sinh viên?
3. Có cần tiếng Anh/tiếng Việt, hay song ngữ?
4. Ảnh chụp M0–M3 đã có chưa, hay dùng placeholder?
5. Có cần chèn kết quả benchmark ARM–PL không? Nếu chưa có, để `TODO_MEASURE`.
6. Có cần phụ lục mã nguồn không, hay chỉ mô tả RTL?

---

## 11. Câu mở đầu nên dùng

“Mình sẽ viết báo cáo LaTeX cho đề tài **Thiết kế CNN tối giản 1 lớp tích chập phát hiện đặc trưng ảnh camera trên Zynq-7020**. Mình đã đọc repo và các kết quả hiện có. Mình sẽ chờ template của bạn để đưa nội dung vào đúng format; trong lúc chờ, mình có thể soạn khung section và bảng số liệu. Mình sẽ không bịa số đo còn thiếu.”
