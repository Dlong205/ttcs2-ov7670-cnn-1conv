# Ảnh thực tế cần chụp cho báo cáo

Chụp bằng điện thoại/máy ảnh, để ngang, độ phân giải tối thiểu 1280×720.
Nên dùng cùng một cảnh, cùng ánh sáng cho M0–M3 để so sánh công bằng.
Tắt đèn flash để tránh lóa màn hình; lau màn hình trước khi chụp.

Lưu ảnh vào chính thư mục này với đúng tên:

| Tên file | Nội dung | Ghi chú |
|---|---|---|
| `m0.jpg` | M0 — ảnh xám toàn khung trước Conv | Chụp toàn bộ vùng ảnh trên màn hình HDMI |
| `m1.jpg` | M1 — trái ảnh vào, phải feature map Sobel X | Chọn FILTER = Sobel X trước khi chụp |
| `m2.jpg` | M2 — Laplacian toàn khung | Chọn FILTER = Laplacian |
| `m3.jpg` | M3 — mosaic 2×2 đủ bốn bộ lọc | Chụp cả bốn góc, không cắt mất nhãn |
| `led.jpg` | Cận cảnh LED1, LED2, LED3 sáng | Chạy bitstream `ov7670_checksum.bit`, reset để test chạy lại |
| `board_setup.jpg` | Toàn cảnh board + OV7670 trên J24 + HDMI | Tuỳ chọn, dùng cho phần nền tảng phần cứng |
| `feat.jpg` | Một feature map đẹp (Sobel X/Laplacian) | Tuỳ chọn, có thể dùng thay một ô M1/M2 |

## Mẹo chụp

1. Đặt máy vuông góc với màn hình, tránh chụp xiên gây méo.
2. Khoanh vùng màn hình vừa đủ, không lấy quá nhiều nền.
3. Với M1/M2/M3, giữ nguyên cảnh và ánh sáng; chỉ đổi chế độ bằng nút.
4. Với ảnh LED checksum, chụp cận cảnh để thấy rõ ba LED sáng; có thể chụp
   thêm ảnh toàn board để thấy đúng board đang chạy.
5. Nếu màn hình có tần số quét gây sọc, giảm tốc độ màn trập hoặc chụp ở góc
   hơi lệch; không dùng ảnh bị sọc nặng.

Sau khi có ảnh, báo lại để mình chèn vào `sections/04_kiem_chung.tex` và
cập nhật danh mục hình. Không cần đổi tên file nếu đã đúng bảng trên.

## Mẫu chèn 2×2 sau khi có ảnh

```latex
\begin{figure}[H]
\centering
\begin{tabular}{@{}cc@{}}
\includegraphics[width=.47\linewidth]{figures/m0.jpg} &
\includegraphics[width=.47\linewidth]{figures/m1.jpg}\\[2pt]
\includegraphics[width=.47\linewidth]{figures/m2.jpg} &
\includegraphics[width=.47\linewidth]{figures/m3.jpg}
\end{tabular}
\caption{Ảnh chụp bốn chế độ M0--M3 trên màn hình HDMI}
\label{fig:m0m3}
\end{figure}
```

Nếu ảnh có tỉ lệ khác 4:3, cắt bớt nền trước khi chèn để bốn ô đều nhau.
