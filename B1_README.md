# B1 — Golden model và vector

## Phạm vi

`golden.py` mô tả đúng một tầng Conv2D valid 3×3: ảnh xám `uint8`, K kernel signed INT8, bias signed 32-bit, tích lũy signed 32-bit, rounding/shift theo plan, rồi ReLU hoặc trị tuyệt đối và clamp về `uint8`. Kết quả có shape `(K, H-2, W-2)`.

Các vector mặc định gồm ảnh gradient theo X/Y, cạnh dọc/ngang/chéo, checkerboard, impulse và ảnh random với seed cố định. Filter bank `edge_abs` có Sobel-X, Sobel-Y, Laplacian và Prewitt-X; bank `gaussian_relu` minh họa mode ReLU. Đây vẫn là một lớp Conv duy nhất.

## Sinh lại vector và hình

Trong thư mục dự án:

```sh
python3 -m pip install -r requirements.txt
python3 generate_vectors.py
```

Mặc định tạo input 32×32 để bắt đầu mô phỏng B2. Có thể đổi kích thước bằng `--width` và `--height`. Khi có ảnh tĩnh thật từ camera UVC, thêm nó vào cùng bộ vector bằng:

```sh
python3 generate_vectors.py --camera-image /path/to/camera_frame.jpg
```

Ảnh camera sẽ được chuyển xám và resize về kích thước vector với bộ lọc BOX.

## Bố cục file `.hex`

- `vectors/inputs/*.hex`: một pixel xám mỗi dòng, theo thứ tự row-major.
- `vectors/<bank>/weights.hex`: mỗi hệ số INT8 là một byte hex bù hai; thứ tự filter-major rồi row-major trong kernel 3×3.
- `vectors/<bank>/bias.hex`: một từ signed 32-bit, 8 chữ số hex bù hai, mỗi filter một dòng.
- `vectors/<bank>/outputs/*.hex`: một dòng cho mỗi pixel hợp lệ theo row-major; mỗi dòng đóng gói K byte, channel 0 trước.
- `vectors/<bank>/metadata.json`: kích thước, bộ lọc, mode, shift và quy ước layout.
- `feature_maps/<bank>/*.png`: ảnh gốc và các feature map sau lượng tử hóa, để kiểm tra trực quan.

Output valid bỏ viền một pixel nên có kích thước `(H-2)×(W-2)`.

## Ảnh camera thật

Trong lần kiểm tra hiện tại, camera vẫn cắm và Zynq nhận USB ID `303a:8000` (`DIY OV2640 ESP32-S3`); hai interface có class USB Video `0x0e`. Nhưng image Linux không bật `CONFIG_USB_VIDEO_CLASS`, không có `uvcvideo` trong `/sys/module` hay `/lib/modules`, và không tạo node camera V4L2 (chỉ có `vcap_dvp` ở `/dev/video0`). Vì vậy chưa lấy được frame; nguyên nhân hiện tại nằm ở driver/kernel, không phải thay đổi dây.

Để không chặn golden model, frame camera thật được chuyển sang B4 sau khi khôi phục driver UVC. Bộ sinh đã hỗ trợ `--camera-image` để đưa frame thật vào cùng quy trình golden/vector ngay khi có thể capture.
