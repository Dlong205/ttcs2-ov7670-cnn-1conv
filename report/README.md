# Báo cáo LaTeX — CNN 1 lớp tích chập trên Zynq-7020

Thư mục này chứa bản báo cáo được chuyển sang mẫu `report` của báo cáo
Thực tập cơ sở 2 (Học viện Kỹ thuật Mật mã). Nội dung số liệu lấy từ repo
`thuc_tap_co_so_2_12_2`; không sửa RTL, testbench, script build hay bitstream.

## Build

Yêu cầu engine XeLaTeX hoặc LuaLaTeX vì báo cáo dùng `fontspec` và tiếng Việt.
Không dùng pdfLaTeX.

Cách 1 — Tectonic (đã dùng để kiểm tra):

```sh
cd report
tectonic -X compile main.tex
```

Cách 2 — TeX Live:

```sh
cd report
latexmk -xelatex -interaction=nonstopmode -halt-on-error main.tex
```

Nếu dùng TeX Live trên Windows, có thể mở `main.tex` bằng TeXstudio/XeLaTeX.
File PDF được tạo tại `report/main.pdf`.

## Font

Preamble tự chọn theo thứ tự:

1. `Times New Roman` nếu máy có;
2. `TeX Gyre Termes` nếu có;
3. `Liberation Serif` nếu không có hai font trên.

## Thứ tự đầu báo cáo

Bìa → Mục lục → Danh mục hình vẽ → Danh mục bảng biểu → Danh mục từ viết tắt → Lời nói đầu → các chương.

## Cấu trúc

```text
report/
├── main.tex                  # preamble + bìa + mục lục + input các chương
├── sections/
│   ├── 00_trang_bia.tex
│   ├── 00_danh_muc_tu_viet_tat.tex
│   ├── 00_loi_noi_dau.tex
│   ├── 01_gioi_thieu.tex
│   ├── 02_co_so_ly_thuyet.tex
│   ├── 03_thiet_ke_he_thong.tex
│   ├── 04_kiem_chung.tex
│   ├── 05_ket_qua_thao_luan.tex
│   └── tai_lieu_tham_khao.tex
├── figures/                  # logo, TikZ, ảnh thực tế (sẽ thêm)
├── refs.bib                  # bản máy đọc của tài liệu tham khảo
└── README.md
```

## Nguồn số liệu

| Nội dung | Nguồn |
|---|---|
| 1.466 LUT, 378 FF, 36 DSP, 0 BRAM, WNS 3,061 ns | `sim/reports/B2_REPORT.md` và report routed B2 |
| Preview: 376 LUT, 352 FF, 48 BRAM, 0 DSP | `hw/vivado/out_ov7670/` |
| Bản 1 kênh: 1.116 LUT, 680 FF, 96 BRAM, 9 DSP | `hw/vivado/out_ov7670_conv/` |
| Bản chính: 2.748 LUT, 959 FF, 136 BRAM, 38 DSP | `hw/vivado/out_ov7670_modes/` |
| Checksum: 2.334 LUT, 477 FF, 0 BRAM, 36 DSP | `hw/vivado/out_ov7670_checksum/` |
| Checksum 0xDFC43CE5 / 0x748EAB5F | `rtl/ov7670_checksum_top.sv`, `BAO_CAO_TIEN_DO.md` |
| 0 sai lệch Verilator | `sim/reports/B2_REPORT.md` |
| Ảnh xám camera, M0–M3 hoạt động | Xác nhận trực quan theo yêu cầu đề tài |

Các số liệu trong báo cáo đều lấy từ log tổng hợp/mô phỏng hoặc từ thiết kế đã
kiểm tra. Không thay số liệu bằng giá trị ước lượng khi chưa có log tương ứng.

## Ảnh cần chụp

Xem `figures/README.md`. Danh sách:

- `m0.jpg`: M0, ảnh xám toàn khung.
- `m1.jpg`: M1, bên trái ảnh vào, bên phải Sobel X.
- `m2.jpg`: M2, Laplacian toàn khung.
- `m3.jpg`: M3, mosaic 2×2 đủ bốn bộ lọc.
- `led.jpg`: cận cảnh LED1, LED2, LED3 sáng khi chạy bitstream checksum.
- `board_setup.jpg`: toàn cảnh board + OV7670 trên J24 + cáp HDMI (tuỳ chọn).

Khi có ảnh, chèn vào mục “Kết quả camera và các chế độ xem” trong
`sections/04_kiem_chung.tex` bằng figure 2×2 dùng `\includegraphics`.
Nếu ảnh có tỉ lệ khác nhau, cắt về cùng tỉ lệ 4:3 trước khi chèn.

## Ghi chú về mẫu

- Giữ nguyên class `report`, `fontspec`, `babel[vietnamese]`, `fancyhdr`,
  `titlesec`, `listings`, `tabularx` và cách đặt bảng grid như mẫu cũ.
- Bìa dùng logo `figures/logo_hvktmm.png` lấy từ mẫu.
- Thông tin sinh viên/giảng viên lấy từ mẫu báo cáo trước; cần xác nhận lại nếu có
  thay đổi.
- `refs.bib` là bản máy đọc để tái sử dụng; bibliography trong PDF hiện dùng
  `thebibliography` trực tiếp để khớp mẫu và tránh phụ thuộc BibTeX.

## Việc còn lại

1. Chụp và chèn ảnh M0–M3, ảnh LED checksum nếu muốn bổ sung hình.
2. Xác nhận lại tên đề tài, học phần, giảng viên, sinh viên.
3. Nếu trường yêu cầu tài liệu tham khảo theo BibTeX, đổi
   `sections/tai_lieu_tham_khao.tex` sang `\bibliographystyle{plain}` +
   `\bibliography{refs}`.
