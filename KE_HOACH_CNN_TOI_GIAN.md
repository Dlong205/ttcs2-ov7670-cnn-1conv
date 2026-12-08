# Kế hoạch: CNN tối giản 1 lớp tích chập

**Tên đề tài đề xuất:**

> **Thiết kế CNN tối giản 1 lớp tích chập phát hiện đặc trưng ảnh camera trên Zynq-7020**

## 1. Định nghĩa phạm vi

“CNN tối giản 1 lớp tích chập” trong đề tài được hiểu là:

- **đúng một lớp Conv 3×3**;
- có **activation** (ReLU hoặc abs);
- có **Max-pool 2×2**;
- đầu ra là **feature map** phục vụ phát hiện đặc trưng;
- **không có FC/Softmax** trong bản chính, vì bài toán không yêu cầu phân loại.

Nếu hội đồng yêu cầu “CNN phải phân loại”, phần mở rộng sẽ thêm:

```text
Conv → ReLU → Max-pool → Global Average Pooling → FC → Softmax
```

## 2. Kiến trúc

```text
OV7670 DVP 640×480 YUV422
   │  J24
   ▼
PL: capture → lấy Y → downsample 2×2 → 320×240 grayscale
   ▼
PL: Conv 3×3, K=4 (Sobel X/Y, Laplacian, Gaussian)
   ▼
PL: bias + ReLU/abs + saturate
   ▼
PL: Max-pool 2×2
   ▼
PL: 4 feature map 159×119 (lưu 160×120×4 kênh, 32-bit)
   ▼
PL: HDMI 640×480p60
   M0 ảnh gốc / M1 before-after / M2 một filter / M3 mosaic
```

## 3. Thay đổi so với bản trước

| Hạng mục | Bản trước | Bản CNN tối giản |
|---|---|---|
| Conv 3×3 | Có | Giữ |
| ReLU/abs | Có | Giữ |
| Max-pool 2×2 | Chưa có | **Thêm** |
| Feature map | 160×120 lấy mẫu thưa | **159×119 sau max-pool** |
| 4 kênh | Có | Giữ |
| FC/Softmax | Không | Không (bản chính) |
| Bit-exact trên board | Chưa | Sẽ thêm checksum test |

## 4. RTL cần có

- `maxpool_2x2.sv`:
  - input 32-bit (4 kênh × 8-bit);
  - line buffer 1 dòng;
  - max 2×2 theo từng byte lane;
  - output 159×119, `tlast` theo dòng.
- `ov7670_modes_top.sv`:
  - chèn max-pool giữa `conv_top` và feature BRAM;
  - feature write dùng output pooled;
  - giữ nút VIEW/FILTER/FREEZE.
- `conv_top.sv`, line buffer/window/MAC/post-process: giữ.

## 5. Kích thước và tài nguyên

- Conv input: 320×240.
- Conv output: 318×238.
- Max-pool: 159×119.
- Feature storage: 160×120×32-bit × 2 bank.
- Source display: 320×240×8-bit single bank.
- Source conv: 320×240×8-bit × 2 bank.
- BRAM dự kiến: ~136–140/140. Cần build kiểm tra; nếu vượt, giảm feature map xuống 80×60 hoặc bỏ double buffer.

## 6. Kiểm chứng

1. **Golden model mở rộng**:
   - Conv 3×3 + bias + ReLU/abs;
   - Max-pool 2×2;
   - so bit-exact với RTL.
2. **Testbench max-pool**:
   - ảnh nhỏ, kích thước lẻ/chẵn;
   - backpressure;
   - `tlast`.
3. **Trên board**:
   - ảnh tĩnh trong BRAM;
   - checksum output PL so với golden;
   - LED pass/fail.
4. **Demo**:
   - M0/M1/M2/M3;
   - 4 filter;
   - freeze snapshot.

## 7. Cách viết báo cáo

- Gọi đúng:
  - “CNN tối giản 1 lớp tích chập” = một lớp conv + activation + pooling.
  - “Feature extractor” nếu không có FC/Softmax.
- Tránh nói:
  - “mạng CNN phân loại đầy đủ” nếu không có FC.
  - “1 lớp mạng” — phải nói “1 lớp tích chập”.
- Ghi rõ:
  - đầu ra là feature map, không phải nhãn;
  - max-pool làm giảm 318×238 → 159×119;
  - 4 kênh tương ứng 4 filter.

## 8. Mở rộng nếu cần phân loại

- Thêm GAP 4 kênh → 4 giá trị.
- FC 4→N + Softmax.
- Train offline bằng PyTorch trên ảnh camera thật.
- Quantize int8, nạp weight.
- Đo accuracy; giữ Conv+Pool trên PL, FC/Softmax có thể PL hoặc PS.
