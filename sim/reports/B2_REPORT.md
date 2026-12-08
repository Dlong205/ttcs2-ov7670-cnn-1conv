# B2 — Kết quả RTL, mô phỏng và Vivado

## Mô phỏng bit-exact

Testbench Verilator đọc vector đã sinh từ B1 và so sánh đầu ra từng pixel/kênh với hex golden.

| Cấu hình | Số ảnh | Pixel đầu ra đã so | Giá trị kênh đã so | Sai lệch |
|---|---:|---:|---:|---:|
| `edge_abs`, K=4, 32×32 | 8 | 7,200 | 28,800 | 0 |
| `gaussian_relu`, K=1, 32×32 | 8 | 7,200 | 7,200 | 0 |
| `edge_abs`, K=4, 7×5 | 8 | 120 | 480 | 0 |

Testbench cũng tạo các khoảng stall xác định trên `m_axis_tready`, xác nhận dữ liệu và `tlast` giữ đúng khi backpressure, kiểm tra kích thước đầu ra `(W−2)×(H−2)` và cờ lỗi. Kết quả cuối: `ALL B2 RTL/GOLDEN COMPARISONS PASSED`.

Lệnh tái chạy: `./sim/run_b2.sh`.

## Vivado

- Tool: Vivado 2020.1.
- Part: `xc7z020clg400-2`.
- Clock: 50 MHz, period 20 ns.
- Trạng thái: synthesis, placement, physical optimization và routing hoàn tất; Vivado báo các ràng buộc timing đã chỉ định đều đạt.
- Routed WNS: **3.061 ns**; TNS: **0 ns**, 0 endpoint vi phạm.
- Tài nguyên ở cấu hình `WIDTH=32`, `HEIGHT=32`, `K=4`: **1,466 LUT**, **378 FF**, **36 DSP48E1**, **0 BRAM**. Hai line buffer được ánh xạ thành distributed RAM.

XDC hiện chỉ đặt clock. I/O delay và pin assignment thuộc tích hợp IP/Block Design; timing cần được kiểm tra lại sau khi nối với AXI DMA và clocks thực tế.

## Giới hạn ticket

Mô phỏng và synthesis kiểm tra datapath `conv_top`. Trọng số/bias/shift/mode đi vào qua cổng ghi cấu hình sideband; cầu AXI-Lite phía PS được nối trong B3 cùng Block Design và AXI DMA. Chưa nạp bitstream lên board.
