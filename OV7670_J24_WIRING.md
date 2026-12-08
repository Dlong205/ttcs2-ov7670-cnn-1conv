# OV7670 → J24 — bảng chân nối

**Board:** 野火 皓月 XC7Z020 (J24 chỉ dùng được với XC7Z020)  
**Nguồn:** J24-5/6 = 3,3 V; GND: J24-3/4/15/16/27/28/39/40.  
**Tắt nguồn trước khi đấu dây.** OV7670 không hot-plug.

## Bảng nối đề xuất

| Tín hiệu OV7670 | J24 pin | FPGA pin | Hướng |
|---|---:|---|---|
| VSYNC | 9 | W6 | Camera → PL |
| HREF | 12 | V8 | Camera → PL |
| PCLK | 10 | V6 | Camera → PL |
| XCLK | 30 | T5 | PL → camera (chỉ nối nếu module không có oscillator) |
| SCL / SIOC | 14 | W10 | PL → camera |
| SDA / SIOD | 17 | V10 | 2 chiều |
| RESET | 18 | V11 | PL → camera |
| PWDN | 29 | U5 | PL → camera |
| D0 | 19 | Y13 | Camera → PL |
| D1 | 20 | Y12 | Camera → PL |
| D2 | 21 | Y6 | Camera → PL |
| D3 | 22 | Y7 | Camera → PL |
| D4 | 23 | Y8 | Camera → PL |
| D5 | 24 | Y9 | Camera → PL |
| D6 | 25 | Y11 | Camera → PL |
| D7 | 26 | W11 | Camera → PL |
| VCC | 5 hoặc 6 | 3,3 V | Nguồn |
| GND | 3/4/15/16/27/28/39/40 | GND | Mass |

## Không dùng

- J24-1/2: 5 V.
- J24-7/8: bank 1,8 V.
- J24-11/W8 và J24-13/W9: UART console (giữ cho debug).
- Không cắm vào header DVP 20 chân cũ.

## Kiểm tra trước khi bật nguồn

1. Module OV7670 là 18 chân hay 20 chân? Đối chiếu silkscreen, vì một số module đảo thứ tự D0..D7.
2. Module có oscillator 12/24 MHz không?
   - Có → để **T5 hở**.
   - Không → nối **T5 → XCLK**, PL xuất 25 MHz.
3. Đo mức I/O của module:
   - 3,3 V → nối trực tiếp.
   - 2,8 V → dùng level shifter/module có level shifter; không lái 3,3 V trực tiếp vào SCL/SDA/XCLK/RESET/PWDN nếu datasheet không cho phép.
4. Đặt tụ 100 nF + 10 µF gần module; dây PCLK ngắn.
5. Nối GND trước, kiểm tra 3,3 V tại module, rồi mới bật board.

## LED debug trên bitstream preview

| LED | Ý nghĩa |
|---|---|
| LED0 | Heartbeat 50 MHz |
| LED1 | SCCB init done |
| LED2 | Đã bắt đầu có frame |
| LED3 | Đã nhận ≥ 2 frame |

Nếu LED1 không sáng: SCCB/chân SCL/SDA/nguồn.  
Nếu LED2 không sáng: PCLK/VSYNC/HREF/D0..D7 hoặc XCLK.  
Nếu LED2 sáng nhưng HDMI đen: HDMI/MMCM hoặc frame bank.

## Nút điều khiển trên bitstream modes

| Nút | FPGA pin | Chức năng |
|---|---|---|
| PL_KEY1 | G19 | Reset |
| PL_KEY2 | G20 | VIEW: M0 → M1 → M2 → M3 |
| PL_KEY3 | H15 | FILTER: Sobel X → Sobel Y → Laplacian → Gaussian |
| PL_KEY4 | G15 | FREEZE: đóng băng khung |

Chế độ:

- **M0**: ảnh xám trước Conv, toàn khung.
- **M1**: trái ảnh vào, phải feature map đang chọn.
- **M2**: feature map đang chọn, toàn khung.
- **M3**: mosaic 2×2 của 4 filter.

LED trên bitstream modes:

- LED0: heartbeat.
- LED1: cfg_done.
- LED2: feat_valid.
- LED3: freeze.
