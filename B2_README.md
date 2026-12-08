# B2 — RTL Conv 3×3 và mô phỏng

## Thiết kế

- `rtl/line_buffer.sv`: lưu hai hàng ảnh trước; `rtl/window_3x3.sv` tạo cửa sổ hợp lệ 3×3.
- `rtl/mac_3x3.sv`: một MAC signed INT8; `conv_top` nhân bản K filter song song.
- `rtl/post_process.sv`: cộng offset làm tròn, dịch phải số học, ReLU/abs và bão hòa về uint8.
- `rtl/conv_top.sv`: AXI-Stream vào/ra, K filter, cấu hình trọng số/bias qua cổng ghi cấu hình đơn giản. `s_axis_tlast` đánh dấu cuối mỗi hàng; `m_axis_tlast` đánh dấu cuối hàng đầu ra. `HEIGHT` hàng đầu vào tạo một frame.
- Datapath có một stage giữ accumulator và một stage hậu xử lý/đầu ra; `tready` dừng pipeline đúng khi đầu ra bị backpressure.

Hai hàng line buffer dùng đọc bất đồng bộ để tạo cửa sổ trong cùng chu kỳ. Vivado có thể ánh xạ chúng thành distributed RAM; phần tổng hợp và timing của target board cần được xem trong báo cáo B2.

Datapath có cổng ghi cấu hình để mô phỏng và nạp hệ số. Cầu AXI-Lite cho PS sẽ nối vào các cổng này ở B3, khi dựng Block Design.

## Mô phỏng so với golden

Testbench đọc trực tiếp input, weights, bias và output hex của B1. Nó chạy 8 pattern cho:

- `edge_abs`, K=4, 32×32.
- `gaussian_relu`, K=1, 32×32.
- `edge_abs`, K=4, 7×5 để kiểm tra kích thước khác.

Ngoài so sánh từng kênh từng pixel, testbench kiểm tra `tlast`, giữ ổn định output khi stall, và kiểm tra cờ lỗi. Chạy lại từ thư mục dự án:

```sh
./sim/run_b2.sh
```

## Tổng hợp và timing trên board target

Target lấy từ tài liệu phần cứng: `xc7z020clg400-2`. XDC B2 đặt clock ban đầu 50 MHz (20 ns), theo oscillator của board. Chạy Vivado 2020.1:

```sh
mkdir -p sim/reports
/media/donglong/tools/Xilinx/Vivado/2020.1/bin/vivado \
  -mode batch -source sim/run_vivado_b2.tcl \
  -log sim/reports/vivado_b2.log -journal sim/reports/vivado_b2.jou
```

Các báo cáo synthesis và routed nằm trong `sim/reports/`. Những cổng giao tiếp ngoài datapath chưa có delay/placement constraint ở ticket này; khi tích hợp Block Design cần kiểm tra lại constraint thực tế.

Tóm tắt số liệu: [sim/reports/B2_REPORT.md](sim/reports/B2_REPORT.md).
