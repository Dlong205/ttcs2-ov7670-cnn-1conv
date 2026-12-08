// PL-only OV7670 preview:
//   OV7670 DVP -> J24 -> 2x2 downsample to 320x240 gray -> BRAM double buffer
//   -> 640x480p60 DVI/HDMI (PL only, no PS software, no DDR).
//
// OV7670 is configured as VGA YUV422. Only the Y byte of each pixel is kept.
// The sensor is expected to provide its own XCLK if the module has an
// oscillator; cam_xclk is still exported on T5 for modules that need it.
module ov7670_preview_top (
    input  logic       clk,          // 50 MHz board oscillator (N18)
    input  logic       rst_n,        // PL key / reset (G19)
    output logic       cam_xclk,     // 25 MHz to OV7670 XCLK (T5), optional
    inout  wire        cam_scl,      // SCCB SCL (W10)
    inout  wire        cam_sda,      // SCCB SDA (V10)
    output logic       cam_reset_n,  // OV7670 RESET (V11)
    output logic       cam_pwdn,     // OV7670 PWDN (U5)
    input  logic       cam_pclk,     // DVP PCLK (V6)
    input  logic       cam_vsync,    // DVP VSYNC (W6)
    input  logic       cam_href,     // DVP HREF (V8)
    input  logic [7:0] cam_data,     // DVP D0..D7 (Y13..W11)
    output logic [2:0] hdmi_tx_p,
    output logic [2:0] hdmi_tx_n,
    output logic       hdmi_clk_p,
    output logic       hdmi_clk_n,
    output logic [3:0] led
);

    localparam int SRC_W = 640;
    localparam int SRC_H = 480;
    localparam int IMG_W = 320;
    localparam int IMG_H = 240;
    localparam int PIXELS = IMG_W * IMG_H;

    // ------------------------------------------------------------------
    // OV7670 SCCB init. The init table is VGA YUV422, 30 fps.
    // ------------------------------------------------------------------
    wire init_done;
    wire [3:0] init_led;
    ov7670_init_top #(
        .NUM_REGS(157),
        .SCCB_WRITE_ADDR(8'h42)
    ) u_init (
        .clk(clk),
        .rst_n(rst_n),
        .cam_scl(cam_scl),
        .cam_sda(cam_sda),
        .cam_reset_n(cam_reset_n),
        .cam_pwdn(cam_pwdn),
        .cam_pclk(cam_pclk),
        .cam_vsync(cam_vsync),
        .cam_href(cam_href),
        .init_done(init_done),
        .led(init_led)
    );

    // 25 MHz XCLK for modules without their own oscillator.
    logic xclk = 1'b0;
    always_ff @(posedge clk) xclk <= ~xclk;
    assign cam_xclk = xclk;

    // ------------------------------------------------------------------
    // PCLK domain: capture Y bytes, downsample 2x2 to 320x240.
    // OV7670 YUV422 byte order is assumed Y0 U0 Y1 V0 (Y at even bytes).
    // If the image looks wrong, change Y_PHASE to 1 (Y at odd bytes).
    // ------------------------------------------------------------------
    (* ram_style = "block" *) logic [7:0] frame0 [0:PIXELS-1];
    (* ram_style = "block" *) logic [7:0] frame1 [0:PIXELS-1];

    (* ASYNC_REG = "TRUE" *) logic [1:0] init_sync = 2'b00;
    always_ff @(posedge cam_pclk) init_sync <= {init_sync[0], init_done};
    wire init_done_p = init_sync[1];

    logic href_q = 1'b0, href_d = 1'b0;
    logic vsync_q = 1'b0, vsync_d = 1'b0;
    logic capturing = 1'b0;
    logic wr_bank = 1'b0;
    logic ready_bank = 1'b0, ready_toggle = 1'b0;
    logic [10:0] byte_in_line = '0;
    logic [9:0]  row = '0;
    logic [17:0] wr_count = '0;
    logic [15:0] gap_cnt = '0;

    wire href_rise = !href_d && href_q;
    wire href_fall = href_d && !href_q;
    wire vsync_fall = vsync_d && !vsync_q;
    wire gap_long = gap_cnt >= 16'd1024;
    wire in_blank = !href_q && gap_cnt >= 16'd256;
    // OV7670 YUV422: Y0 U0 Y1 V0. Keep bytes 0, 4, 8, ... and even rows.
    wire y_byte = (byte_in_line[1:0] == 2'd0);
    wire write_pixel = init_done_p && capturing && href_q &&
                       row < SRC_H && byte_in_line < 2*SRC_W &&
                       !row[0] && y_byte && wr_count < PIXELS;

    always_ff @(posedge cam_pclk) begin
        href_d  <= href_q;
        vsync_d <= vsync_q;
        href_q  <= cam_href;
        vsync_q <= cam_vsync;

        if (!init_done_p) begin
            capturing    <= 1'b0;
            wr_bank      <= 1'b0;
            ready_bank   <= 1'b0;
            ready_toggle <= 1'b0;
            byte_in_line <= '0;
            row          <= '0;
            wr_count     <= '0;
            gap_cnt      <= '0;
        end else begin
            if (href_q) gap_cnt <= '0;
            else if (gap_cnt != 16'hFFFF) gap_cnt <= gap_cnt + 1'b1;

            if (!capturing) begin
                if ((vsync_fall && in_blank) || (href_rise && gap_long)) begin
                    capturing    <= 1'b1;
                    byte_in_line <= '0;
                    row          <= '0;
                    wr_count     <= '0;
                end
            end else if (wr_count == PIXELS) begin
                capturing    <= 1'b0;
                ready_bank   <= wr_bank;
                ready_toggle <= ~ready_toggle;
                wr_bank      <= ~wr_bank;
            end else if (href_fall) begin
                byte_in_line <= '0;
                row          <= row + 1'b1;
            end else if (href_q) begin
                byte_in_line <= byte_in_line + 1'b1;
                if (write_pixel)
                    wr_count <= wr_count + 1'b1;
            end
        end
    end

    always_ff @(posedge cam_pclk) begin
        if (write_pixel) begin
            if (wr_bank) frame1[wr_count[16:0]] <= cam_data;
            else         frame0[wr_count[16:0]] <= cam_data;
        end
    end

    // ------------------------------------------------------------------
    // HDMI pixel clock: 50 MHz -> 125 MHz serial, 25 MHz pixel.
    // 640x480 @ ~59.5 Hz, enough for OV7670 VGA preview.
    // ------------------------------------------------------------------
    wire clk_fb, clk_fb_buf, clk_5x_raw, clk_pix_raw;
    wire clk_5x, clk_pix, locked;
    MMCME2_BASE #(
        .BANDWIDTH("OPTIMIZED"),
        .CLKIN1_PERIOD(20.0),
        .DIVCLK_DIVIDE(1),
        .CLKFBOUT_MULT_F(15.0),
        .CLKOUT0_DIVIDE_F(6.0),
        .CLKOUT1_DIVIDE(30)
    ) u_mmcm (
        .CLKIN1(clk),
        .CLKFBIN(clk_fb_buf),
        .RST(!rst_n),
        .PWRDWN(1'b0),
        .CLKFBOUT(clk_fb),
        .CLKOUT0(clk_5x_raw),
        .CLKOUT1(clk_pix_raw),
        .LOCKED(locked)
    );
    BUFG u_fb_buf  (.I(clk_fb),     .O(clk_fb_buf));
    BUFG u_5x_buf  (.I(clk_5x_raw), .O(clk_5x));
    BUFG u_pix_buf (.I(clk_pix_raw),.O(clk_pix));

    // ------------------------------------------------------------------
    // HDMI read side: 640x480p60, source 320x240 stretched 2x.
    // ------------------------------------------------------------------
    logic [9:0] h = '0, v = '0;
    wire [8:0] x_src = h[9:1];
    wire [7:0] y_src = v[8:1];
    wire [17:0] rd_addr;
    logic [7:0] q0, q1;
    logic de_q = 1'b0, hs_q = 1'b1, vs_q = 1'b1;
    logic [2:0] ready_sync = '0;
    (* ASYNC_REG = "TRUE" *) logic [1:0] bank_sync = '0;
    logic seen_toggle = 1'b0, pending_valid = 1'b0, pending_bank = 1'b0;
    logic display_bank = 1'b0, frame_valid = 1'b0;
    logic [7:0] frame_count = '0;

    assign rd_addr = (h < 640 && v < 480) ? (18'(y_src) * IMG_W + 18'(x_src)) : 18'd0;

    always_ff @(posedge clk_pix) begin
        q0 <= frame0[rd_addr];
        q1 <= frame1[rd_addr];
    end

    always_ff @(posedge clk_pix) begin
        ready_sync <= {ready_sync[1:0], ready_toggle};
        bank_sync  <= {bank_sync[0], ready_bank};

        if (!locked || !rst_n) begin
            h <= '0; v <= '0;
            de_q <= 1'b0; hs_q <= 1'b1; vs_q <= 1'b1;
            seen_toggle <= 1'b0;
            pending_valid <= 1'b0;
            pending_bank <= 1'b0;
            display_bank <= 1'b0;
            frame_valid <= 1'b0;
            frame_count <= '0;
        end else begin
            if (ready_sync[2] != seen_toggle) begin
                seen_toggle  <= ready_sync[2];
                pending_valid <= 1'b1;
                pending_bank  <= bank_sync[1];
            end

            if (h == 0 && v == 480 && pending_valid) begin
                display_bank <= pending_bank;
                frame_valid  <= 1'b1;
                frame_count  <= frame_count + 1'b1;
                pending_valid <= 1'b0;
            end

            de_q <= (h < 640) && (v < 480);
            hs_q <= !(h >= 656 && h < 752);
            vs_q <= !(v >= 490 && v < 492);

            if (h == 799) begin
                h <= '0;
                if (v == 524) v <= '0;
                else          v <= v + 1'b1;
            end else begin
                h <= h + 1'b1;
            end
        end
    end

    wire [7:0] gray = display_bank ? q1 : q0;
    wire [23:0] rgb = de_q && frame_valid ? {gray, gray, gray} : 24'h000000;

    rgb2dvi #(.kGenerateSerialClk(1'b0)) u_dvi (
        .TMDS_Clk_p(hdmi_clk_p),
        .TMDS_Clk_n(hdmi_clk_n),
        .TMDS_Data_p(hdmi_tx_p),
        .TMDS_Data_n(hdmi_tx_n),
        .aRst(!locked || !rst_n),
        .aRst_n(1'b1),
        .vid_pData(rgb),
        .vid_pVDE(de_q),
        .vid_pHSync(hs_q),
        .vid_pVSync(vs_q),
        .PixelClk(clk_pix),
        .SerialClk(clk_5x)
    );

    logic [24:0] heartbeat = '0;
    always_ff @(posedge clk) heartbeat <= heartbeat + 1'b1;

    assign led = {frame_count >= 2, frame_valid, init_done, heartbeat[24]};
endmodule
