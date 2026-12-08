# B0 — Ghi chú kiểm tra môi trường

**Ngày kiểm tra:** 2026-11-18; cập nhật 2026-11-19  
**Trạng thái:** B0 đã được bạn duyệt. Board là XC7Z020, Linux/HDMI đang hoạt động; lần kiểm tra gần nhất xác nhận ESP32-S3 vẫn cắm và enumerate đúng USB UVC, nhưng kernel hiện tại thiếu driver UVC nên không tạo node video. Preview tự chạy đã tắt. Kernel có Xilinx DMA engine, còn IP/bridge DMA của đề tài cần tích hợp.

## Đã xác minh trên máy phát triển hiện tại

| Hạng mục | Kết quả | Phạm vi kết luận |
|---|---|---|
| Máy phát triển | Ubuntu 22.04.5 LTS, x86_64, kernel `6.8.0-149-generic` | Đây là máy host, không phải Linux trên Zynq. |
| Vivado/Vitis | Lần tìm đầu tiên không thấy trong PATH/các thư mục mặc định. Kiểm tra lại theo vị trí bạn cung cấp đã xác nhận Vivado 2020.1 tại `/media/donglong/tools/Xilinx/Vivado/2020.1` và Vitis 2020.1 tại `/media/donglong/tools/Xilinx/Vitis/2020.1`; lệnh `-version` chạy được. | Có thể tổng hợp RTL cho XC7Z020-2CLG400I. Bản Vivado là 2020.1, còn PetaLinux trên board là 2022.2; cần lưu ý tương thích khi đóng gói IP/device tree. |
| Board/JTAG | Board hiện xuất hiện qua Digilent FT232H (`0403:6014`). OpenOCD quét JTAG được IDCODE `0x23727093` (Xilinx Zynq-7020); ARM DAP cũng được nhận dạng. | Xác nhận chip của kit là XC7Z020. Không nạp bitstream và không reset board trong lần kiểm tra này. |
| Linux trên kit | Device Tree báo `Embedfire ZYNQ Board`; boot args có `board=zynq7020`; banner là PetaLinux 2022.2 (`S10071807`), kernel `5.15.0-xilinx`, ARMv7. | Đã lấy được từ UART console. |
| UART console | Adapter UART CH340 xuất hiện ở `/dev/ttyUSB0`, 115200 8N1. Đăng nhập console để chạy các lệnh kiểm tra chỉ đọc. | Board đang boot và cho phép truy vấn Linux. |
| Camera V4L2 trên host | Trước khi nạp firmware UVC, camera tích hợp Chicony xuất hiện ở `/dev/video0`. Sau khi nạp firmware, ESP32-S3 xuất hiện trên PC ở `/dev/video2` và `/dev/video3`; `/dev/video2` có MJPEG 640×480@15 fps. | Xác nhận webcam UVC trên PC; kết quả trên Zynq được ghi riêng bên dưới. |
| UVC trên kit | Sau khi nạp firmware, PC từng nhận `303a:8000 DIY OV2640 ESP32-S3`; bạn cũng từng thấy preview camera trên HDMI Zynq. Ở lần UART kiểm tra mới nhất, thiết bị vẫn hiện tại USB port `1-1.4`, VID:PID `303a:8000`, hai interface USB Video class `0x0e`, subclass `01`/`02`; nhưng `CONFIG_USB_VIDEO_CLASS` không được bật, không có `/sys/module/uvcvideo` hay module trong `/lib/modules`, và `v4l2-ctl --list-devices` chỉ thấy `vcap_dvp` ở `/dev/video0`. | Camera vẫn kết nối và enumerate; kernel image hiện tại không có driver UVC nên không có node capture. Khi làm B4 cần image/kernel có `uvcvideo` tương thích. `lsusb` không có sẵn; dùng sysfs, `dmesg` và V4L2. |
| Preview camera khởi động cùng Linux | Đã xác định `/etc/rc5.d/S99webcam-preview` trỏ tới `/etc/init.d/webcam-preview`. Script gọi GStreamer với nguồn `/dev/video1` và đích `/dev/fb0`. Hiện symlink nằm ở `/etc/rc5.d/disabled.webcam-preview`; không có tiến trình `gst-launch`. | Preview tự chạy đang tắt; đổi tên symlink ngay trong `rc5.d` để giữ đường dẫn tương đối hợp lệ. Bật/tắt thủ công bằng lệnh trong mục cập nhật 2026-11-19. |
| DMA trên kit | Kernel config có `CONFIG_DMA_ENGINE=y`, `CONFIG_XILINX_DMA=y`, `CONFIG_UIO=y`; `CONFIG_UDMABUF` không bật. Có PL330 và các thiết bị Xilinx frame-buffer DMA (`43c70000`, `43ca0000`, `43cb0000`), nhưng chưa thấy AXI DMA platform device hoặc `/dev/dma*`, `/dev/udmabuf*`, `/dev/uio*`. | Kernel đã có hỗ trợ Xilinx DMA engine; IP AXI DMA của đề tài chưa có trong thiết kế đang chạy và chưa có userspace bridge. Cần thêm IP/device-tree cho thiết kế mới và chọn cách cấp buffer/điều khiển userspace. |
| HDMI trên kit | Connector `HDMI-A-1` báo `connected`/`enabled`, DRM link `Good`, DPMS `On`. Framebuffer `/dev/fb0` đang ở 1280×720, 24 bpp; màn hình quảng bá đến 1920×1080@60. | HDMI và framebuffer hiện hoạt động ở mức driver/link. Chưa kiểm tra trực quan nội dung đang hiển thị. |

## Việc theo dõi sau B0

1. Ở B4, dùng kernel/image có `CONFIG_USB_VIDEO_CLASS` hoặc module `uvcvideo` tương thích với `5.15.0-xilinx`; sau đó xác nhận node V4L2 và capture một số khung. USB ID hiện đã xác nhận đúng camera UVC, nên không cần đổi dây để xử lý lỗi driver này.
2. Khi thiết kế PL, thêm AXI DMA vào block design/device tree và chọn cách cấp buffer/điều khiển userspace; kernel hiện có DMA engine nhưng chưa có instance cho IP Conv.
3. Dùng Vivado/Vitis 2020.1 đã tìm thấy tại `/media/donglong/tools/Xilinx`; kiểm tra tương thích phiên bản khi đóng gói IP/device tree cho PetaLinux 2022.2.
4. Xác nhận riêng với cô hạn nộp, cỡ ảnh demo và yêu cầu kernel học được hay kernel cố định.

## Điều kiện đóng ticket

B0 yêu cầu xác định chip, trạng thái nhận UVC và khả năng DMA của image Linux. Đã ghi nhận chip XC7Z020; camera enumerate đúng USB UVC nhưng kernel hiện tại không có driver để tạo V4L2 node; kernel có Xilinx DMA engine nhưng IP/bridge cho Conv cần tích hợp. B0 đã được duyệt; driver UVC và capture là việc tích hợp tiếp theo.

## Quan sát ban đầu trước khi nạp firmware UVC, ngày 2026-11-19

- Sau khi bật nguồn, JTAG nhận lại IDCODE `0x23727093` (XC7Z020); UART vào được console PetaLinux 2022.2, kernel `5.15.0-xilinx`.
- USB Host của Zynq thấy `303a:1001 USB JTAG/serial debug unit`. Không có USB video interface trong log; `v4l2-ctl --list-devices` vẫn chỉ thấy `vcap_dvp` tại `/dev/video0`, không có UVC camera node. Module `uvcvideo` được nạp nhưng camera chưa chạy như UVC trong cấu hình hiện tại.
- Có thể camera ESP32-S3 đang nối bằng cổng/firmware USB debug thay vì UVC; đây là khả năng cần kiểm tra, chưa kết luận nguyên nhân. Nếu có webcam UVC thương mại, thử trên USB Host Zynq để tách lỗi driver board khỏi firmware/cổng ESP32.
- HDMI báo `connected` và `enabled`; `modetest` báo link-status `Good`, DPMS `On`. Framebuffer `/dev/fb0` của driver `xlnx` đang ở 1280×720, 24 bpp; màn hình cũng quảng bá 1920×1080@60. Xác nhận được link và mode qua kernel, chưa kiểm tra trực quan nội dung ảnh trên màn hình.
- DMA: `CONFIG_DMA_ENGINE=y`, `CONFIG_XILINX_DMA=y`; thiết kế hiện tại có Xilinx framebuffer DMA, nhưng chưa có AXI DMA instance hay userspace bridge cho IP Conv mới.

**Kết luận của lần kiểm tra ban đầu:** ESP32 chưa ở chế độ UVC; HDMI link và framebuffer đã lên nhưng chưa kiểm tra trực quan. Các quan sát này được giữ lại làm mốc trước khi nạp firmware.

## Cập nhật sau khi nạp firmware và tắt preview tự chạy, ngày 2026-11-19

- Đã lưu bản dump 16 MiB của flash ESP32-S3 trước khi ghi firmware tại `hardware_backups/esp32s3_before_uvc_20261119.bin` (SHA-256: `c3d5e522687946926a446b617a2fe46ec1913ae76f3d33b51daec9ea002f5732`).
- Đã nạp firmware UVC cho ESP32-S3 + OV2640. Trên PC thiết bị hiện là `303a:8000 DIY OV2640 ESP32-S3`; V4L2 tạo `/dev/video2` và `/dev/video3`; `/dev/video2` quảng bá MJPEG 640×480 ở 15 fps. Cheese đã được mở với `/dev/video2` để xem camera.
- Sau khi nối camera vào USB Host Zynq, bạn báo màn hình HDMI hiện hình camera. Đây là bằng chứng đường xem trước webcam có hoạt động; chưa phải đầu ra Conv/CNN và chưa phải phép so bit-exact.
- Dịch vụ tự chạy được tìm thấy tại `/etc/init.d/webcam-preview`; nó mở `/dev/video1` và đẩy hình vào `/dev/fb0`. Đã dừng dịch vụ và đổi tên symlink khởi động thành `/etc/rc5.d/disabled.webcam-preview`. Script dịch vụ vẫn còn để bật thủ công. Xác nhận sau khi dừng: không còn tiến trình `gst-launch`.
- Kiểm tra V4L2 hiện tại trên Zynq: `OV2640 ESP32-S3: UVC CAM1` xuất hiện ở `/dev/video1`, `/dev/video2`, `/dev/media0`. `/dev/video1` hỗ trợ MJPEG 640×480 ở 15 fps; `/dev/video2` không liệt kê định dạng capture.
- Lệnh điều khiển qua UART:
  - Xem trước thủ công: `/etc/init.d/webcam-preview start`
  - Dừng xem trước: `/etc/init.d/webcam-preview stop`
  - Bật tự chạy lại khi boot: `mv /etc/rc5.d/disabled.webcam-preview /etc/rc5.d/S99webcam-preview`
  - Tắt tự chạy lại: `mv /etc/rc5.d/S99webcam-preview /etc/rc5.d/disabled.webcam-preview`
- Khi làm B4, node hiện tại là `/dev/video1`; có thể xác nhận bằng `v4l2-ctl --list-devices` và `v4l2-ctl -d /dev/video1 --list-formats-ext`. Dừng `webcam-preview` trước khi capture thử để tránh hai tiến trình cùng chiếm camera. `lsusb` không được cài sẵn trên image Zynq hiện tại.

**Kết luận B0 cập nhật:** Đã xác định chip, Linux, DMA, camera và công cụ host. Camera từng chạy UVC trên PC và từng có preview trên Zynq; lần kiểm tra mới nhất cho thấy thiết bị USB còn kết nối nhưng kernel hiện tại không có driver UVC. Vivado/Vitis 2020.1 có sẵn; IP AXI DMA/bridge vẫn cần tích hợp. B0 đã được duyệt.

## Kiểm tra driver camera khi bắt đầu B1, ngày 2026-11-19

- Không yêu cầu đổi dây. USB Host Zynq có thiết bị `1-1.4`; sysfs trả `idVendor=303a`, `idProduct=8000`, manufacturer `DIY`, product `OV2640 ESP32-S3`.
- Hai interface trả USB class `0x0e` (Video), subclass `0x01` và `0x02` (VideoControl/VideoStreaming), đúng dạng thiết bị UVC.
- `v4l2-ctl --list-devices` chỉ thấy `vcap_dvp output 0` tại `/dev/video0`; `/dev/video1` không tồn tại. `/proc/config.gz` có `CONFIG_MEDIA_SUPPORT=y` và `CONFIG_VIDEO_DEV=y`, nhưng không có `CONFIG_USB_VIDEO_CLASS`. Không có `/sys/module/uvcvideo` và không tìm thấy module UVC trong `/lib/modules/5.15.0-xilinx`.
- Preview autostart vẫn đang tắt: `/etc/rc5.d/disabled.webcam-preview` tồn tại, symlink `S99webcam-preview` không tồn tại, và không có tiến trình `gst-launch`.
- Vì vậy chưa thể lấy frame camera thật cho B1. B1 dùng vector tổng hợp; lấy frame thật chuyển sang B4 sau khi kernel có driver UVC tương thích. [B1_README.md](B1_README.md) mô tả cách thêm frame qua `--camera-image`.
