# Kế hoạch mới: OV7670 → PL → Conv → HDMI

**Cập nhật:** 2026-12-08  
**Định hướng mới:** bỏ đường ESP32-S3 USB/UVC; camera OV7670 cắm trực tiếp vào **J24** (ưu tiên) hoặc J25; toàn bộ đường ảnh chạy trong **PL**.

---

## 1. Kiến trúc chốt

```text
OV7670 (DVP 8-bit)
   │  PCLK / VSYNC / HREF / D0..D7
   ▼
J24 (PL IO)
   ▼
PL: DVP capture → tách kênh Y → async FIFO → AXI-Stream
   ▼
PL: Conv 3×3 (line buffer + window + K filter + bias/ReLU/abs)
   ▼
PL: frame buffer / stream formatter
   ▼
PL: HDMI TX → màn hình
```

- **Không dùng** ESP32-S3, USB UVC, MJPEG, V4L2, `uvcvideo`, Linux camera app.
- **Không dùng** PS để giải mã/tiền xử lý ảnh.
- PS chỉ còn vai trò tối thiểu:
  - cấp `FCLK` cho PL;
  - cấp DDR nếu dùng frame buffer lớn qua AXI HP/VDMA.
- Nếu muốn **PL thuần túy**, dùng BRAM làm frame buffer:
  - 640×480 × 1 kênh = 307 KB → vừa BRAM 4,9 Mb.
  - 320×240 × 4 kênh = 307 KB → vừa BRAM.
  - 640×480 × 4 kênh = 1,2 MB → không vừa BRAM, cần DDR hoặc chỉ hiển thị 1 kênh/lần.

---

## 2. Chọn J24 hay J25?

**Khuyến nghị: J24.**

| Lý do | J24 | J25 |
|---|---|---|
| Có 3,3 V | Có (chân 5/6) | Không thấy 3,3 V, chỉ có 5 V |
| Đã có pin map camera đã kiểm chứng | Có, dùng với OV2640 trong `cnn_doan2` | Chưa có map camera |
| Đủ chân DVP + SCCB + XCLK | Có | Có IO nhưng thiếu nguồn 3,3 V |
| UART console | W8/W9 ở J24-11/13 | Không ảnh hưởng |

> J24 chỉ dùng được với core **XC7Z020** — board của bạn đúng chip này.

Nếu bắt buộc J25: phải cấp 3,3 V cho camera từ J24 hoặc nguồn ngoài, nối chung GND, và kiểm tra lại bank voltage trước khi cắm.

---

## 3. Đấu dây OV7670 vào J24

> **Tắt nguồn trước khi đấu dây.** OV7670 không hỗ trợ hot-plug.

### 3.1. Bảng tín hiệu đề xuất

| Tín hiệu OV7670 | J24 pin | FPGA pin | Hướng | Ghi chú |
|---|---:|---|---|---|
| VSYNC | 9 | W6 | Camera → PL | |
| HREF | 12 | V8 | Camera → PL | |
| PCLK | 10 | V6 | Camera → PL | |
| XCLK | 30 | T5 | PL → camera | Chỉ nối nếu module **không** có oscillator 12/24 MHz |
| SCL (SIOC) | 14 | W10 | PL → camera | SCCB ~100–400 kHz |
| SDA (SIOD) | 17 | V10 | 2 chiều | Cần pull-up 4,7 kΩ lên 3,3 V |
| RESET | 18 | V11 | PL → camera | |
| PWDN | 29 | U5 | PL → camera | |
| D0 | 19 | Y13 | Camera → PL | |
| D1 | 20 | Y12 | Camera → PL | |
| D2 | 21 | Y6 | Camera → PL | |
| D3 | 22 | Y7 | Camera → PL | |
| D4 | 23 | Y8 | Camera → PL | |
| D5 | 24 | Y9 | Camera → PL | |
| D6 | 25 | Y11 | Camera → PL | |
| D7 | 26 | W11 | Camera → PL | |
| VCC | 5 hoặc 6 | 3,3 V | Nguồn | Xem cảnh báo điện áp bên dưới |
| GND | 3/4/15/16/27/28/39/40 | GND | Mass | Nối chung GND |

**Không dùng:**
- J24-1/2: 5 V.
- J24-7/8: bank 1,8 V.
- J24-11/W8 và J24-13/W9: UART console.
- J24-15/16/27/28/39/40: GND, có thể dùng mass.

### 3.2. Cảnh báo điện áp OV7670

- Module OV7670 phổ biến dùng core 2,8 V; nhiều module có regulator 3,3 V và level shifter, nhưng **không phải tất cả**.
- Trước khi cắm:
  1. Cấp 3,3 V cho module qua nguồn ngoài hoặc J24, đo điện áp rail I/O.
  2. Nếu I/O chỉ 2,8 V, **không lái trực tiếp 3,3 V từ FPGA vào SCL/SDA/XCLK/RESET/PWDN** nếu datasheet không cho phép; dùng level shifter hoặc module có sẵn level shifter.
  3. Đo mức cao trên D0..D7: FPGA 3,3 V nhận 2,8 V thường vẫn đọc được, nhưng đường FPGA → camera phải đúng mức.
- Nếu module có oscillator 12 MHz riêng: **để XCLK T5 hở**, không nối.
- Nếu module không có oscillator: cấp XCLK 12–25 MHz từ PL. Đề xuất 25 MHz (chia từ 50 MHz) hoặc 24 MHz bằng MMCM.

### 3.3. Nguồn và mass

- Nối VCC vào J24-5 hoặc 6 (3,3 V), GND vào nhiều chân GND của J24.
- Đặt tụ 100 nF + 10 µF gần module.
- Dây càng ngắn càng tốt; PCLK 24–25 MHz, dây dài dễ nhiễu.

---

## 4. Đường dữ liệu PL

### 4.1. Capture DVP

- Sample dữ liệu theo **PCLK**, không theo system clock.
- Dùng `VSYNC` để bắt đầu frame, `HREF` để đánh dấu vùng pixel hợp lệ.
- Tạo:
  - `tuser` = pixel đầu frame;
  - `tlast` = pixel cuối frame (hoặc cuối dòng, tùy tầng sau).
- Chuyển từ miền PCLK sang miền system clock bằng **async FIFO**.
- Nếu OV7670 xuất YUV422:
  - byte đầu của cặp là Y (grayscale);
  - chỉ lấy Y, bỏ U/V;
  - hoặc giữ cả 2 byte nếu muốn xử lý màu sau này.
- Nếu OV7670 xuất RGB565:
  - mỗi pixel 2 byte;
  - chuyển xám bằng `Y = 0.299R + 0.587G + 0.114B` hoặc xấp xỉ shift/add.

### 4.2. Conv

- Dùng lại IP hiện có: `line_buffer`, `window_3x3`, `mac_3x3`, `post_process`, `conv_top`.
- Input 8-bit Y; K = 1–4 filter (khuyến nghị 4 cho bản PL thuần).
- Output 8-bit/kênh; nếu 4 kênh, đóng gói 32-bit.
- Giữ chế độ **valid**: output `(W−2)×(H−2)` hoặc zero-padding nếu muốn giữ kích thước.

### 4.3. Frame buffer / hiển thị

**Phương án A — PL thuần, BRAM:**
- 640×480, 1 kênh: 307 KB → vừa BRAM.
- 320×240, 4 kênh: 307 KB → vừa BRAM.
- Double buffer 320×240×2 = 153 KB → thoải mái.
- Hiển thị 1 feature map 640×480 hoặc mosaic 4 map 320×240 trên canvas 640×480 (cần tính BRAM cẩn thận).

**Phương án B — PL + DDR (khuyến nghị nếu muốn 640×480 × 4–8 kênh):**
- Dùng AXI HP + VDMA hoặc AXI DMA để ghi frame buffer ra DDR.
- PS không chạy app camera; chỉ giữ DDR controller/FCLK.
- HDMI đọc frame buffer qua VDMA.
- Cách này vẫn là “data path PL”, nhưng dùng DDR của PS.

### 4.4. HDMI

- HDMI TX là PL (board 皓月 dùng PL HDMI).
- Ưu tiên 640×480p60 hoặc 720p; upscale nearest-neighbor nếu cần.
- Có chế độ **test pattern** (color bar/gradient) để kiểm tra HDMI trước khi debug camera.

---

## 5. SCCB cho OV7670

- OV7670 dùng SCCB, gần giống I2C:
  - 7-bit address thường **0x21** (write 0x42, read 0x43).
  - SCL/SDA cần pull-up 4,7 kΩ lên 3,3 V.
- Nếu “chỉ PL”: viết **SCCB master nhỏ trong PL** + ROM chứa bảng register init.
- Nếu cho phép PS hỗ trợ một lần: có thể dùng PS I2C để init SCCB, sau đó PL chạy data path. Nhưng để đúng yêu cầu “PL-only”, nên làm PL SCCB.
- Bảng init tối thiểu:
  - reset mềm;
  - chọn YUV422 hoặc RGB565;
  - VGA/QVGA;
  - tần số frame;
  - AEC/AGC/AWB;
  - test pattern (color bar) để bring-up.
- Nên có một test “đọc ID/thanh ghi” trước khi capture.

---

## 6. Kiến trúc test / verify

1. **SCCB test**: PL ghi/đọc một register OV7670, xuất trạng thái qua UART hoặc LED.
2. **DVP capture test**: testbench tạo PCLK/VSYNC/HREF/data giả lập; kiểm tra số pixel/frame, `tuser/tlast`.
3. **Color bar test**: camera xuất test pattern; capture và hiển thị HDMI; xác nhận không lệch dòng/cột.
4. **Conv bit-exact**: ảnh test + golden Python; so từng pixel.
5. **Single-frame**: chụp 1 frame, chạy conv, lưu/display.
6. **Stream**: camera → conv → HDMI liên tục; đo fps.
7. **Benchmark**: ARM vs PL nếu còn dùng PS; nếu PL-only thì đo tài nguyên/timing/fps.

---

## 7. Lộ trình sửa lại

| Bước | Nội dung mới | Sản phẩm |
|---|---|---|
| **B0** | Đấu dây OV7670 vào J24; đo nguồn/IO; xác nhận SCCB ID | Ảnh đấu dây + log SCCB |
| **B1** | Giữ golden model hiện có; thêm ảnh test từ OV7670 khi capture được | `golden.py`, vector |
| **B2** | Giữ RTL Conv + testbench bit-exact hiện có | RTL, báo cáo B2 |
| **B3 mới** | PL DVP capture + test pattern + SCCB init | Bitstream capture, log pixel |
| **B4 mới** | Single-frame: capture → conv → lưu/display | Ảnh feature map |
| **B5 mới** | Stream camera → conv → HDMI | Demo stream, fps |
| **B6** | Đo tài nguyên/timing/fps; so sánh 1 kênh vs 4 kênh | Bảng số liệu |
| **B7** | Tùy chọn: kernel học được / 320×240 | Báo cáo |
| **B8** | Báo cáo, slide, video demo | Bộ hồ sơ |

**Bỏ khỏi kế hoạch cũ:**
- ESP32-S3 UVC, USB host, MJPEG decode, V4L2/`uvcvideo`.
- B4 “snapshot camera trên Linux” theo đường USB.
- Các bước phụ thuộc driver UVC.
- B3 cũ (DMA ảnh tĩnh qua PS) có thể giữ làm test phụ cho conv, nhưng không còn là đường chính.

---

## 8. Rủi ro chính

| Rủi ro | Cách giảm |
|---|---|
| OV7670 I/O 2,8 V không tương thích 3,3 V | Đo module; dùng level shifter/module có regulator |
| Module không có oscillator, thiếu XCLK | Cấp XCLK 24–25 MHz từ PL (T5) |
| Sai thứ tự chân D0..D7 | Đối chiếu silkscreen module; test color bar/ID |
| Sai cực VSYNC/HREF/PCLK | Testbench + logic analyzer; thử cả cạnh lên/xuống |
| Dây dài, nhiễu PCLK 24 MHz | Dây ngắn, GND nhiều điểm, tụ decoupling |
| BRAM không đủ cho 640×480 × 4 kênh | Dùng 320×240 hoặc DDR/VDMA |
| SCCB không ACK | Kiểm tra address 0x21, pull-up, XCLK, PWDN/RESET |
| HDMI không lên | Test pattern PL trước, tách lỗi camera/conv/HDMI |

---

## 9. Việc cần chốt ngay

1. Module OV7670 của bạn là loại **18 chân hay 20 chân**, có **FIFO** không?
2. Module có **oscillator 12/24 MHz** trên board không?
3. Đo được **mức I/O** của module là 2,8 V hay 3,3 V?
4. Bạn muốn **PL thuần BRAM** (nhẹ, ít kênh) hay **PL + DDR** (640×480 nhiều kênh)?
5. Chốt **J24** hay **J25** (mình khuyên J24).

Chốt 5 điểm này là có thể sửa pinmap/XDC và viết module capture DVP + SCCB ngay.

---

## 10. Trạng thái build preview (2026-12-08)

Đã build thành công bitstream **OV7670 preview PL-only**:

- File: `artifacts/ov7670_preview.bit`
- Top: `rtl/ov7670_preview_top.sv`
- SCCB init: `rtl/ov7670_init_top.sv` + `rtl/ov7670_vga_yuv422.mem`
- XDC: `hw/vivado/ov7670_preview.xdc`
- Build script: `hw/vivado/build_ov7670_preview.tcl`
- Program script: `hw/vivado/program_ov7670_preview.tcl`

Tài nguyên (ước lượng từ Vivado):

- 376 LUT, 352 FF, 48 BRAM, 0 DSP, 30 IOB.
- Timing: đạt; clock 50 MHz (N18), PCLK 25 MHz, pixel clock 25 MHz.

Bitstream này **chỉ là preview camera → HDMI** để kiểm tra dây/SCCB/DVP.  
Bước tiếp theo là ghép `conv_top` 3×3 vào giữa capture và frame buffer.

