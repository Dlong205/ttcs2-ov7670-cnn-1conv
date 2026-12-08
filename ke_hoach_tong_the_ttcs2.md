# Kế hoạch tổng thể: Thực tập cơ sở 2

**Đề tài:** CNN 1 lớp Conv phát hiện đặc trưng trên ảnh camera
**Nền tảng:** Kit Zynq-7020 (Linux) + webcam tự làm ESP32-S3 + OV2640 (USB UVC)
**Thời lượng giả định:** 8 tuần (điều chỉnh theo hạn nộp thật)

> **Cập nhật 2026-12-08 — đổi hướng camera:** Từ nay dùng **OV7670 cắm trực tiếp J24/J25, toàn bộ đường ảnh chạy trong PL**; bỏ ESP32-S3 USB/UVC/MJPEG/V4L2. Kế hoạch chi tiết và bảng đấu dây mới nằm ở **[KE_HOACH_PL_OV7670.md](KE_HOACH_PL_OV7670.md)**. Các mục B0–B8 bên dưới giữ làm tham khảo; các bước phụ thuộc USB/UVC không còn là đường chính.

> Cách dùng file này: làm tuần tự từng bước. Mỗi bước có **sản phẩm** và **tiêu chí xong**. Chỉ sang bước sau khi bước trước đạt tiêu chí. Đánh dấu vào checklist ở mục 10.

## Cập nhật theo board thực tế (2026-11-19)

- **Đã xác nhận:** board là XC7Z020; đang chạy PetaLinux 2022.2, kernel `5.15.0-xilinx`; UART console hoạt động.
- **HDMI:** Linux báo connector đã kết nối/bật, link tốt và framebuffer đang ở 1280×720. Bạn đã nhìn thấy hình camera trên màn hình qua dịch vụ `webcam-preview` có sẵn của Linux; đây là đường xem webcam, chưa phải đầu ra CNN của đề tài.
- **Camera (trạng thái kiểm tra mới nhất):** Dây vẫn nối; USB Host Zynq thấy đúng `303a:8000 DIY OV2640 ESP32-S3`, với interface USB Video class `0x0e`. Tuy nhiên kernel đang chạy không bật `CONFIG_USB_VIDEO_CLASS`, không có module `uvcvideo`, nên hiện chỉ có `/dev/video0` của `vcap_dvp`, chưa có node V4L2 cho ESP32. Trước đó camera từng được PC nhận và bạn từng thấy preview HDMI; hiện trạng cần khôi phục driver trước khi capture.
- **DMA:** kernel có Xilinx DMA engine, nhưng thiết kế đang chạy chưa có AXI DMA instance hay userspace bridge cho IP Conv. Phần tích hợp DMA vẫn cần làm.
- **Công cụ phát triển:** đã xác nhận Vivado 2020.1 và Vitis 2020.1 tại `/media/donglong/tools/Xilinx`; target board theo tài liệu phần cứng là XC7Z020-2CLG400I (Vivado part `xc7z020clg400-2`).
- **Ảnh hưởng đến thứ tự:** B1 (golden model) và B2 (RTL/testbench) không cần camera. B4 cần bật/cung cấp driver UVC tương thích với kernel trước khi capture. B3 có thể dùng Vivado/Vitis hiện có, nhưng vẫn cần thiết kế tích hợp AXI DMA. B5 hoàn tất khi stream ổn định, feature map được hiển thị qua HDMI hoặc PC fallback, và có số liệu. B0 và B1 đã được duyệt; B2 đã có kết quả; B3 đã build nhưng chưa có log chạy trên board.

Ghi chép kiểm tra chi tiết: [ticket_b0_ghi_chu_moi_truong.md](ticket_b0_ghi_chu_moi_truong.md).

---

## 0. Các quyết định đã chốt

### Phạm vi chức năng của bản chính

- Đề tài kết thúc ở **một tầng Conv2D 3×3 chạy trên PL**. Tầng này nhận ảnh xám một kênh và có thể áp dụng `K` bộ lọc song song để tạo `K` feature map; nhiều bộ lọc không có nghĩa là nhiều tầng Conv.
- Bản chính dùng các kernel INT8 cố định để phát hiện đặc trưng (ví dụ Sobel-X/Y, Laplacian, Gaussian). Có thể cấu hình trọng số, bias và hậu xử lý; không huấn luyện mô hình trong luồng bắt buộc.
- Đầu ra là feature map để quan sát/đo đạc. **Không** xây bộ phân loại hoàn chỉnh: không thêm tầng Conv thứ hai, pooling, fully connected, softmax hay nhãn phân loại vào bản chính.
- PS/Linux nhận ảnh, giải mã MJPEG, chuyển xám/resize và chuyển dữ liệu qua DMA; PL thực hiện đúng một tầng Conv. Bản chính phải có snapshot và xử lý khung liên tục theo yêu cầu đã ghi nhận; không đặt ngưỡng fps tối thiểu. HDMI là mục tiêu hiển thị, có phương án hiển thị feature map trên PC nếu đường HDMI ứng dụng bị kẹt.
- Kernel học được chỉ là mở rộng tùy chọn nếu sau này được yêu cầu; pooling/FC/phân loại nằm ngoài scope này và chỉ thêm khi bạn duyệt thay đổi phạm vi.

| Nội dung | Quyết định |
|---|---|
| Phạm vi | Đề tài độc lập, tự viết toàn bộ RTL, golden model, test vector. Project CNN phân loại PCB (`cnn_doan2`) là môn/đồ án khác, chỉ là tiền lệ kỹ thuật, không dùng code, model, dữ liệu |
| Yêu cầu của cô | Có **cả hai chế độ**: chụp một khung (snapshot) và stream liên tục. Stream càng nhanh càng tốt, **không có fps tối thiểu** |
| Kernel | 3×3, trọng số INT8 có dấu, pixel xám 8-bit không dấu |
| Kiến trúc IP | Line buffer 2 dòng + window 3×3 + K filter song song (1 pixel/clock), giao tiếp AXI-Stream |
| Cỡ ảnh | WIDTH/HEIGHT là parameter; bắt đầu kiểm tra ở 32×32; 160×120 là cỡ demo chính; 320×240 là mở rộng nếu còn thời gian/tài nguyên |
| Xử lý biên | "valid": ảnh ra nhỏ đi 2 pixel mỗi chiều (W−2)×(H−2) |
| Đường truyền camera | ESP32-S3 gửi MJPEG UVC 640×480 (~15 fps); USB Host hiện nhận đúng thiết bị nhưng image Linux chưa có driver UVC nên B4 cần khôi phục V4L2 capture |
| Đường dữ liệu PS–PL | AXI DMA (tự tích hợp, kiểm chứng bare-metal trước) |

---

## 1. Kiến trúc hệ thống

```
OV2640 → ESP32-S3 (MJPEG UVC)
      → USB Host Zynq → Linux/V4L2
      → PS: giải mã JPEG → xám → resize
      → AXI DMA (MM2S) → IP Conv 3×3 (PL) → AXI DMA (S2MM)
      → PS → HDMI (hoặc PC fallback)
```

**Hai chế độ chạy trên cùng một IP (RTL không đổi):**

| | Snapshot | Stream |
|---|---|---|
| Hành vi | Lấy 1 khung, xử lý, lưu ảnh vào/ra | Lặp liên tục từng khung camera |
| Mục đích | Chứng minh đúng (bit-exact), lấy hình cho báo cáo | Demo thời gian thực, đo fps/độ trễ/tải CPU |
| Độ ưu tiên | Làm trước, bắt buộc | Làm sau, tối ưu càng nhiều càng tốt |

Lưu ý khi báo cáo: bên trong PL dữ liệu chạy dạng luồng pixel, nhưng camera → Zynq truyền theo từng khung qua USB. Gọi đúng là "xử lý khung liên tục", không phải luồng pixel trực tiếp từ cảm biến.

---

## 2. Thứ tự ưu tiên và phương án dự phòng

- **Bắt buộc:** golden model, RTL, bit-exact (mô phỏng), chạy ảnh tĩnh trên board, snapshot từ camera, stream khung liên tục (không yêu cầu fps tối thiểu), so sánh ARM–PL và báo cáo.
- **Mục tiêu trình diễn:** hiển thị feature map qua HDMI; nếu vướng phần hiển thị thì lưu/gửi feature map lên PC để trình bày. Ghi số đo thực tế, không đặt ngưỡng fps.
- **Tùy chọn ngoài bản chính:** thử trọng số Conv học được nhưng vẫn giữ đúng một tầng Conv; ảnh lớn 320×240 và tối ưu sâu. Pooling/FC/phân loại không thuộc scope hiện tại.

**Nếu bị kẹt:**
- Kẹt UVC hoặc driver Linux → dùng ảnh tĩnh và một webcam UVC thương mại để tách lỗi firmware khỏi lỗi board; phần Conv vẫn hoàn chỉnh.
- Kẹt DMA trên Linux → giữ kết quả bare-metal làm bằng chứng đúng, ghi rõ giới hạn.
- Kẹt HDMI → gửi feature map về PC (Ethernet/UART) và hiển thị bằng Python.

---

## 3. Lộ trình từng bước

### Bước 0 (tuần 1): kiểm tra môi trường

**Việc làm**
1. Đọc mã chip trên board: XC7Z020 hay XC7Z010 (nếu 7010, giảm filter hoặc chia sẻ MAC).
2. Ghi lại phiên bản Vivado/Vitis, image Linux, kernel của đề tài.
3. Kiểm tra Linux nhận webcam ESP32-S3:
   ```
   lsusb
   dmesg | tail -n 50
   v4l2-ctl --list-devices
   v4l2-ctl -d /dev/video0 --list-formats-ext
   zcat /proc/config.gz | grep -i UVC     # cần CONFIG_USB_VIDEO_CLASS
   ```
   Nếu lỗi, cắm thử một webcam UVC thương mại để biết lỗi ở firmware ESP32 hay driver board.
4. Kiểm tra image Linux có hỗ trợ AXI DMA hay không (driver `xilinx-dma`, `udmabuf`, UIO).
5. Chốt với cô: hạn nộp, cỡ ảnh demo, có yêu cầu kernel học được không.

**Sản phẩm:** một trang ghi chú môi trường (chip, công cụ, kết quả các lệnh trên).
**Tiêu chí xong:** biết chắc chip, biết UVC chạy hay không, biết DMA có sẵn hay phải tự thêm.

---

### Bước 1 (tuần 1–2): golden model Python

**Việc làm**
1. Viết hàm `conv3x3_int8(img, weights, bias, shift, mode)` bằng NumPy theo đúng công thức ở mục 4.
2. Tạo bộ test vector: ảnh pattern (gradient, cạnh dọc/ngang, bàn cờ), ảnh ngẫu nhiên. Thêm frame camera thật khi có thể capture UVC; hiện chuyển phần lấy frame thật sang B4 vì kernel Zynq chưa có driver UVC.
3. Xuất file `.hex`/`.mem` cho input, weights và output chuẩn để testbench đọc.
4. Vẽ feature map để kiểm tra bằng mắt (Sobel-X, Sobel-Y, Laplacian, Gaussian).

**Sản phẩm:** [golden.py](golden.py), [generate_vectors.py](generate_vectors.py), [B1_README.md](B1_README.md), thư mục `vectors/`, hình trong `feature_maps/`.
**Tiêu chí xong:** chạy lại cho kết quả giống nhau; Sobel cho biên đúng như mong đợi.

**Tiến độ hiện tại:** golden model và vector tổng hợp đã sinh, kiểm tra lặp lại và hướng Sobel đạt. Frame camera thật được chuyển sang B4: UART xác nhận camera vẫn cắm và enumerate là `303a:8000`, nhưng kernel thiếu `CONFIG_USB_VIDEO_CLASS`/`uvcvideo`, nên chưa có node V4L2 để lấy ảnh. Bộ sinh đã nhận `--camera-image` để thêm frame sau khi driver được khôi phục. B1 đã được bạn review; đã chuyển sang B2.

---

### Bước 2 (tuần 2–3): RTL và mô phỏng

**Việc làm**
1. Viết `line_buffer`, `window_3x3`, `mac_3x3` (K filter), `post_process` (bias, rounding, shift, saturate, ReLU/abs), `conv_top` (AXI-Stream in/out).
2. Viết testbench đọc vector từ Bước 1, ghi output, so sánh từng pixel với golden.
3. Kiểm tra các trường hợp biên: dòng đầu/cuối, cột đầu/cuối, tlast, ảnh WIDTH khác nhau.
4. Chạy tổng hợp Vivado sơ bộ để xem LUT/DSP/BRAM/timing.

**Sản phẩm:** RTL, testbench, báo cáo mô phỏng (số pixel lệch).
**Tiêu chí xong:** **0 pixel lệch** trên toàn bộ vector; tổng hợp không vi phạm timing ở clock mục tiêu.

**Tiến độ hiện tại:** RTL hai-stage, testbench và vector mô phỏng đã hoàn thành. Verilator so khớp 0 sai lệch trên 3 cấu hình (K=4 và K=1, ảnh 32×32 và 7×5), có kiểm tra backpressure/tlast. Vivado 2020.1 tổng hợp và route target `xc7z020clg400-2` ở 50 MHz: WNS 3.061 ns, TNS 0; 1466 LUT, 378 FF, 36 DSP, 0 BRAM. Báo cáo ở [sim/reports/B2_REPORT.md](sim/reports/B2_REPORT.md). Cấu hình đang đi vào datapath qua cổng ghi sideband; AXI-Lite register bridge được để cho bước tích hợp B3. B2 đang chờ bạn review.

---

### Bước 3 (tuần 4): chạy ảnh tĩnh trên board (bare-metal)

**Việc làm**
1. Tạo block design: PS + AXI DMA + IP Conv + AXI-Lite cấu hình.
2. Dùng Vitis standalone: nạp ảnh tĩnh vào DDR, DMA vào IP, DMA ra, so sánh với golden bằng chương trình trên PS.
3. In kết quả qua UART: số pixel lệch.

**Sản phẩm:** bitstream, chương trình C, log kết quả.
**Tiêu chí xong:** **0 pixel lệch** giữa golden và board. Từ đây lỗi RTL và lỗi driver được tách bạch.

---

### Bước 4 (tuần 5): snapshot từ camera trên Linux

**Việc làm**
1. Khôi phục hỗ trợ UVC trước: dùng image/kernel có `CONFIG_USB_VIDEO_CLASS` hoặc module `uvcvideo` tương thích với kernel `5.15.0-xilinx`; xác nhận camera tạo node V4L2 và capture được frame. Sau đó đưa IP lên Linux: chọn driver DMA (`xilinx-dma`, `udmabuf` hoặc `dma-proxy`), kiểm tra cache sync.
2. Viết ứng dụng V4L2: mở camera, lấy **một** khung MJPEG, giải mã, chuyển xám, resize (area), đưa qua IP, lưu feature map.
3. Lưu một số khung thật để dùng lại làm vector cho golden.
4. Cố định phơi sáng/cân bằng trắng (AEC/AGC/AWB) trong firmware hoặc qua điều khiển UVC để ảnh ổn định.

**Sản phẩm:** ứng dụng snapshot, ảnh vào/ra thật, kết quả so khớp golden trên khung thật.
**Tiêu chí xong:** feature map từ khung camera thật **khớp bit-exact với golden** chạy trên cùng khung.

---

### Bước 5 (tuần 6): stream liên tục và hiển thị feature map

**Việc làm**
1. Vòng lặp nhận khung → xử lý → hiển thị liên tục.
2. Ưu tiên xuất HDMI (bắt đầu 720p nếu 1080p có vấn đề): hiển thị ảnh gốc xám và feature map cạnh nhau, phóng bằng nearest-neighbor. Nếu app HDMI bị kẹt, lưu/gửi feature map lên PC để trình bày.
3. Gắn timestamp (`clock_gettime(CLOCK_MONOTONIC)`) ở từng chặng; ghi log fps và độ trễ.
4. Ghi **mốc cơ bản** (chưa tối ưu): fps, độ trễ, tải CPU.

**Sản phẩm:** demo stream chạy, file log số liệu mốc.
**Tiêu chí xong:** chạy ổn định ít nhất vài phút không treo; feature map xem được qua HDMI hoặc PC fallback; có số liệu mốc.

---

### Bước 6 (tuần 7): tối ưu stream và đo đạc

Thực hiện **từng tối ưu một, đo lại sau mỗi tối ưu** để có bảng so sánh:

1. Giảm độ phân giải ESP32 gửi (ví dụ 320×240) so với 640×480.
2. libjpeg-turbo (NEON) và giải mã giảm tỉ lệ (1/2, 1/4).
3. Pipeline nhiều luồng: nhận+giải mã / DMA / hiển thị, double buffering.
4. Giảm copy: buffer mmap V4L2, buffer DMA dùng chung, ghi thẳng framebuffer.

**So sánh ARM và PL** (cùng input, cùng model):
- ARM: C thuần `-O3` và bản NEON.
- PL: IP Conv qua DMA.
- Đo ở **nhiều cỡ ảnh** (32×32, 160×120, 320×240): latency mỗi khung, thông lượng, **mức dùng CPU** (`/proc/stat` hoặc `top`), sai khác số học (phải = 0).
- Lưu ý: ở ảnh nhỏ, overhead DMA có thể khiến ARM ngang hoặc nhanh hơn PL; vẫn báo cáo số đo thật. PL còn có lợi ở chỗ giải phóng CPU.

**Sản phẩm:** bảng fps theo từng tối ưu, bảng ARM–PL, biểu đồ thời gian từng chặng, báo cáo Vivado (LUT/DSP/BRAM/Fmax/WNS, công suất nếu đo được).
**Tiêu chí xong:** có số liệu trước/sau cho mỗi tối ưu và kết luận chặng nghẽn.

---

### Bước 7 (tuần 7–8, tùy chọn ngoài phạm vi bản chính): mở rộng

- **Kernel học được:** nếu muốn thử, train riêng trọng số cho đúng một tầng `Conv2d(1→K, 3×3)` trên tập công khai rồi quantize INT8; chỉ thay bộ trọng số và so sánh feature map với Sobel. Không thêm pooling/FC vào bản chính.
- **Ảnh lớn 320×240:** kiểm tra timing/BRAM và fps.

**Tiêu chí xong (nếu chọn làm):** kernel học được chạy bit-exact với golden đã quantize. Bước này không chặn hoàn thành hay demo bản chính.

---

### Bước 8 (tuần 8): báo cáo và demo

1. Hoàn thiện báo cáo (cấu trúc ở mục 8).
2. Quay video demo 30–60 giây: camera → feature map trên HDMI (hoặc PC nếu HDMI bị kẹt), kèm fps đo được nếu stream đã chạy.
3. Dọn mã nguồn, ghi hướng dẫn tái lập (phiên bản công cụ, lệnh, bitstream).

---

## 4. Đặc tả IP Conv (chốt trước khi viết RTL)

**Tham số:** `WIDTH`, `HEIGHT`, `K` (số filter, 4–8), `DATA_W = 8`.

**Số học (dùng chung golden, testbench, RTL)**
```
acc[k]  = Σ_{i,j} w[k][i][j] * pix[i][j] + bias[k]        # 9 phép nhân/filter
r[k]    = (acc[k] + (1 << (shift-1))) >>> shift             # làm tròn half-up, shift >= 1
out[k]  = clamp( relu(r[k]) , 0, 255 )                      # mode ReLU
out[k]  = clamp( |r[k]|     , 0, 255 )                      # mode trị tuyệt đối
```
- Pixel: 8-bit không dấu. Trọng số: INT8 có dấu. Accumulator: tối thiểu 20 bit có dấu (9×255×127 < 2^19); dùng 32 bit cho đơn giản.
- Sobel dùng mode trị tuyệt đối (hoặc cặp kênh ±), kernel học được dùng ReLU. Xấp xỉ độ lớn gradient |Gx|+|Gy| tính ở bước hậu xử lý riêng.
- Nếu muốn đơn giản hơn, có thể dùng cắt bớt bit thay cho làm tròn, nhưng phải thống nhất ở mọi nơi.

**Giao tiếp**
- AXI-Stream vào: 8-bit/pixel, `tlast` cuối mỗi dòng (hoặc cuối khung, chốt một quy ước).
- AXI-Stream ra: K kênh × 8-bit (gói K byte mỗi pixel), kích thước (W−2)×(H−2).
- AXI-Lite: thanh ghi PS cho trọng số, bias, shift, mode (ReLU/abs) và bypass tùy chọn, nối vào datapath ở B3; B2 mô phỏng datapath qua cổng ghi sideband.
- Độ trễ pipeline xấp xỉ một dòng ảnh cộng vài chu kỳ; ghi lại con số đo được.

**Tài nguyên dự kiến:** 8 filter × 9 = 72 MAC, XC7Z020 có 220 DSP; xác nhận lại bằng Vivado.

---

## 5. Đo đạc: các chỉ số cần thu

| Chỉ số | Cách đo | Dùng ở |
|---|---|---|
| Số pixel lệch | So golden với RTL sim, board bare-metal, board Linux | Bước 2, 3, 4 |
| fps toàn hệ thống | Đếm khung/giây từ log timestamp | Bước 5, 6 |
| Độ trễ (khung → HDMI) | Timestamp lúc nhận và lúc hiển thị | Bước 5, 6 |
| Thời gian từng chặng | Timestamp: nhận, giải mã, tiền xử lý, DMA, Conv, hiển thị | Bước 6 |
| Tải CPU | `/proc/stat` hoặc `top` khi chạy ARM-only so với PL | Bước 6 |
| Tài nguyên/timing | Báo cáo Vivado: LUT, DSP, BRAM, Fmax, WNS | Bước 2, 6 |

Mỗi con số cần ghi kèm cấu hình đo (cỡ ảnh, clock, build, image Linux) để tái lập.

---

## 6. Xử lý nhiễu và độ ổn định ảnh

- Khóa AEC/AGC/AWB của OV2640 (firmware ESP32 hoặc điều khiển UVC).
- Chuyển xám trước, resize bằng area averaging để giảm răng cưa và nhiễu.
- Tùy chọn: lọc Gaussian 3×3 trước lớp Conv, hoặc ngưỡng sau ReLU.
- Kiểm chứng bằng khung thật đã lưu, không chỉ ảnh tổng hợp.

---

## 7. Rủi ro và cách giảm

| Rủi ro | Cách giảm |
|---|---|
| Thiết bị ESP32 enumerate đúng UVC nhưng kernel Zynq hiện không có `uvcvideo`/`CONFIG_USB_VIDEO_CLASS` | Ở B4, dùng image/kernel có driver UVC tương thích hoặc bổ sung module tương ứng; xác nhận node V4L2 rồi mới capture. Không phải lỗi do đổi dây/cổng; `lsusb` không có sẵn trên image hiện tại |
| UVC treo khi mở lại stream | Reset phiên USB, ghi lại workaround |
| Giải mã MJPEG chậm trên Cortex-A9 | Giảm độ phân giải, libjpeg-turbo, giải mã giảm tỉ lệ, đa luồng |
| DMA trên Linux khó (driver, device tree, cache; hiện chưa có AXI DMA instance/bridge cho Conv) | Bố trí Vivado/Vitis; kiểm chứng bare-metal trước (Bước 3); chọn cách cấp buffer/điều khiển userspace như `udmabuf`/`dma-proxy` |
| Bản cài Vivado/Vitis trên host là 2020.1, Linux trên board là PetaLinux 2022.2 | Dùng Vivado 2020.1 tổng hợp target XC7Z020-2CLG400I; kiểm tra tương thích khi đóng gói IP/device tree và tích hợp Vitis ở B3 |
| HDMI link đã lên nhưng chưa xác nhận hình do ứng dụng đề tài xuất ra | Ở B5, chạy ứng dụng hiển thị mẫu và kiểm tra trực tiếp trên màn hình trước khi chốt demo HDMI |
| Lệch 1 pixel/1 dòng trong window | Test bằng ảnh pattern; so từng tensor với golden |
| Lệch số học Python–RTL | Chốt công thức ở mục 4 từ đầu, dùng chung cho mọi nơi |
| Kẹt lịch ở phần stream | Giữ snapshot hoàn chỉnh trước; stream là phần cộng thêm |

---

## 8. Kết quả sẽ công bố cho cô

| Nhóm | Nội dung | Cách trình bày |
|---|---|---|
| Đầu vào | Khung camera màu, ảnh xám sau resize, ma trận kernel INT8 | Hình ghép: ảnh màu → ảnh xám → kernel |
| Đầu ra | Feature map từng filter (Sobel-X, Sobel-Y, Laplacian, Gaussian, kernel học nếu làm) | Ảnh cạnh nhau, cùng một đầu vào |
| Tính đúng | Số pixel lệch giữa golden, RTL sim, board | Bảng 3 cột (mục tiêu 0) |
| Hiệu năng stream | fps, độ trễ, biểu đồ thời gian từng chặng, fps trước/sau mỗi tối ưu | Bảng + biểu đồ cột |
| ARM so với PL | Latency, thông lượng, tải CPU ở 3 cỡ ảnh | Bảng |
| Tài nguyên | LUT, DSP, BRAM, Fmax, WNS | Bảng ngắn |
| Demo | Video camera → feature map trên HDMI hoặc PC fallback, kèm fps đo được | 30–60 giây |

**Cấu trúc báo cáo gợi ý:** 1) Giới thiệu và yêu cầu; 2) Lý thuyết Conv và lượng tử hóa; 3) Thiết kế RTL; 4) Tích hợp hệ thống (snapshot, stream); 5) Kết quả và đo đạc; 6) Hạn chế và hướng mở rộng; 7) Kết luận.

---

## 9. Hướng mở rộng (chỉ nêu trong báo cáo)

- Nối OV2640 trực tiếp vào PL qua DVP để có luồng pixel thật (rủi ro cao, cần module và driver riêng).
- Nhiều lớp Conv, quantization-aware training, cấu hình trọng số động.

---

## 10. Checklist tiến độ

- [x] B0 (đã kiểm kê và duyệt): XC7Z020-2CLG400I; PetaLinux 2022.2/kernel 5.15; USB Host nhận ESP32 UVC nhưng kernel hiện thiếu driver `uvcvideo`; preview tự khởi động đã tắt; kernel có Xilinx DMA engine nhưng IP/bridge của đề tài cần tích hợp; Vivado/Vitis 2020.1 đã tìm thấy tại `/media/donglong/tools/Xilinx`.
- [x] B1 (đã review): golden model, vector tổng hợp và feature map đã sinh; frame camera thật chuyển sang B4 vì kernel hiện không có driver UVC. Hạn nộp/yêu cầu kernel học được cần xác nhận với cô.
- [x] B2 (đã có kết quả): RTL + testbench so khớp 0 sai lệch; Vivado route đạt 50 MHz trên target XC7Z020-2CLG400I.
- [ ] B3 cũ (dừng): AXI wrapper mô phỏng 0 sai lệch; bitstream/XSA/ELF đã build; không còn là đường chính vì đổi sang OV7670 PL-only.
- [ ] B3 mới: OV7670 J24/J25 → PL DVP capture + SCCB + test pattern; xem [KE_HOACH_PL_OV7670.md](KE_HOACH_PL_OV7670.md)
- [ ] B4 mới: single-frame camera → conv → lưu/display
- [ ] B5 mới: stream camera → conv → HDMI
- [ ] B6: đo tài nguyên/timing/fps; nếu còn dùng PS thì thêm bảng ARM–PL
- [ ] B7 (tùy chọn): kernel học được / ảnh 320×240
- [ ] B8: báo cáo, video demo, mã nguồn và hướng dẫn tái lập

---

## 11. Cần chốt với cô hoặc xác nhận sớm

- Hạn nộp (số tuần thật) để co giãn lịch.
- Có bắt buộc kernel học được hay chỉ cần kernel cố định.
- Cỡ ảnh demo mong muốn.
- Chip thực tế là XC7Z020 hay XC7Z010; image Linux và driver DMA được phép dùng.
