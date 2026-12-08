// PL-only OV7670 preview:
//   OV7670 DVP -> J24 -> 2x2 downsample to 320x240 gray -> BRAM double buffer
//   -> 640x480p60 DVI/HDMI (PL only, no PS software, no DDR).
//
// OV7670 is configured as VGA YUV422. Only the Y byte of each pixel is kept.
// The sensor is expected to provide its own XCLK if the module has an
// oscillator; cam_xclk is still exported on T5 for modules that need it.
module ov7670_conv_top (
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
    localparam int OUT_W = IMG_W - 2;
    localparam int OUT_H = IMG_H - 2;
    localparam int OUT_PIXELS = OUT_W * OUT_H;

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

    // Conv output feature-map banks: one selected channel, 318x238.
    (* ram_style = "block" *) logic [7:0] feat0 [0:OUT_PIXELS-1];
    (* ram_style = "block" *) logic [7:0] feat1 [0:OUT_PIXELS-1];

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
    // Conv 3x3 pass: read the completed 320x240 frame from BRAM, stream it
    // through conv_top, store one selected channel into a feature-map bank.
    // This keeps camera PCLK and conv/system clock independent.
    // ------------------------------------------------------------------
    function automatic logic [7:0] weight_byte(input logic [5:0] idx);
        case (idx)
            // Sobel X
            6'd0: weight_byte = 8'hFF; 6'd1: weight_byte = 8'h00; 6'd2: weight_byte = 8'h01;
            6'd3: weight_byte = 8'hFE; 6'd4: weight_byte = 8'h00; 6'd5: weight_byte = 8'h02;
            6'd6: weight_byte = 8'hFF; 6'd7: weight_byte = 8'h00; 6'd8: weight_byte = 8'h01;
            // Sobel Y
            6'd9: weight_byte = 8'hFF; 6'd10: weight_byte = 8'hFE; 6'd11: weight_byte = 8'hFF;
            6'd12: weight_byte = 8'h00; 6'd13: weight_byte = 8'h00; 6'd14: weight_byte = 8'h00;
            6'd15: weight_byte = 8'h01; 6'd16: weight_byte = 8'h02; 6'd17: weight_byte = 8'h01;
            // Laplacian
            6'd18: weight_byte = 8'h00; 6'd19: weight_byte = 8'hFF; 6'd20: weight_byte = 8'h00;
            6'd21: weight_byte = 8'hFF; 6'd22: weight_byte = 8'h04; 6'd23: weight_byte = 8'hFF;
            6'd24: weight_byte = 8'h00; 6'd25: weight_byte = 8'hFF; 6'd26: weight_byte = 8'h00;
            // Gaussian
            6'd27: weight_byte = 8'h01; 6'd28: weight_byte = 8'h02; 6'd29: weight_byte = 8'h01;
            6'd30: weight_byte = 8'h02; 6'd31: weight_byte = 8'h04; 6'd32: weight_byte = 8'h02;
            6'd33: weight_byte = 8'h01; 6'd34: weight_byte = 8'h02; 6'd35: weight_byte = 8'h01;
            default: weight_byte = 8'h00;
        endcase
    endfunction

    logic        cfg_weight_we;
    logic [1:0]  cfg_weight_filter;
    logic [3:0]  cfg_weight_index;
    logic signed [7:0] cfg_weight_data;
    logic        cfg_bias_we;
    logic [1:0]  cfg_bias_filter;
    logic signed [31:0] cfg_bias_data;
    logic [4:0]  cfg_shift;
    logic        cfg_mode_abs;
    logic [5:0]  cfg_count;
    logic        cfg_active;
    logic        cfg_done;
    logic        conv_rst;

    wire         conv_s_ready;
    logic [7:0]  conv_s_data;
    logic        conv_s_valid;
    logic        conv_s_last;
    wire [31:0]  conv_m_data;
    wire         conv_m_valid;
    wire         conv_m_last;
    wire         conv_m_ready;
    wire         conv_error;

    assign cfg_bias_we = 1'b0;
    assign cfg_bias_filter = 2'd0;
    assign cfg_bias_data = 32'sd0;
    assign cfg_shift = 5'd3;
    assign cfg_mode_abs = 1'b1;
    assign conv_rst = !rst_n || (!cfg_active && !cfg_done);

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            cfg_count <= '0;
            cfg_active <= 1'b0;
            cfg_done <= 1'b0;
            cfg_weight_we <= 1'b0;
            cfg_weight_filter <= '0;
            cfg_weight_index <= '0;
            cfg_weight_data <= '0;
        end else begin
            cfg_weight_we <= 1'b0;
            if (!cfg_active && !cfg_done) begin
                if (cfg_count < 6'd16)
                    cfg_count <= cfg_count + 1'b1;
                else begin
                    cfg_active <= 1'b1;
                    cfg_count <= '0;
                end
            end else if (cfg_active) begin
                if (cfg_count < 6'd36) begin
                    cfg_weight_we <= 1'b1;
                    cfg_weight_filter <= cfg_count / 9;
                    cfg_weight_index <= cfg_count % 9;
                    cfg_weight_data <= $signed(weight_byte(cfg_count));
                    cfg_count <= cfg_count + 1'b1;
                end else begin
                    cfg_active <= 1'b0;
                    cfg_done <= 1'b1;
                end
            end
        end
    end

    conv_top #(.WIDTH(IMG_W), .HEIGHT(IMG_H), .K(4)) u_conv (
        .clk(clk),
        .rst(conv_rst),
        .s_axis_tdata(conv_s_data),
        .s_axis_tvalid(conv_s_valid),
        .s_axis_tready(conv_s_ready),
        .s_axis_tlast(conv_s_last),
        .m_axis_tdata(conv_m_data),
        .m_axis_tvalid(conv_m_valid),
        .m_axis_tready(conv_m_ready),
        .m_axis_tlast(conv_m_last),
        .cfg_weight_we(cfg_weight_we),
        .cfg_weight_filter(cfg_weight_filter),
        .cfg_weight_index(cfg_weight_index),
        .cfg_weight_data(cfg_weight_data),
        .cfg_bias_we(cfg_bias_we),
        .cfg_bias_filter(cfg_bias_filter),
        .cfg_bias_data(cfg_bias_data),
        .cfg_shift(cfg_shift),
        .cfg_mode_abs(cfg_mode_abs),
        .error_sticky(conv_error)
    );

    (* ASYNC_REG = "TRUE" *) logic [1:0] cap_toggle_sync;
    (* ASYNC_REG = "TRUE" *) logic [1:0] cap_bank_sync;
    always_ff @(posedge clk) begin
        cap_toggle_sync <= {cap_toggle_sync[0], ready_toggle};
        cap_bank_sync   <= {cap_bank_sync[0], ready_bank};
    end

    logic        proc_active;
    logic        proc_seen_toggle;
    logic        proc_bank;
    logic        proc_src_valid;
    logic        proc_src_done;
    logic [7:0]  frame0_q, frame1_q;
    logic [7:0]  proc_src_data;
    logic [17:0] proc_src_index;
    logic [8:0]  proc_src_x;
    logic [7:0]  proc_src_y;
    logic [8:0]  proc_out_x;
    logic [7:0]  proc_out_y;
    logic [17:0] proc_out_index;
    logic        proc_wr_bank;
    logic        proc_feat_ready_bank;
    logic        proc_feat_toggle;

    // Read both capture banks synchronously so Vivado infers BRAM instead of
    // trying to build 320x240 arrays out of distributed LUT RAM.
    always_ff @(posedge clk) begin
        frame0_q <= frame0[proc_src_index];
        frame1_q <= frame1[proc_src_index];
    end

    assign conv_s_data = proc_src_data;
    assign conv_s_valid = proc_src_valid;
    assign conv_s_last = (proc_src_x == IMG_W-1);
    assign conv_m_ready = proc_active;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            proc_active <= 1'b0;
            proc_seen_toggle <= 1'b0;
            proc_bank <= 1'b0;
            proc_src_valid <= 1'b0;
            proc_src_done <= 1'b0;
            proc_src_data <= '0;
            proc_src_index <= '0;
            proc_src_x <= '0;
            proc_src_y <= '0;
            proc_out_x <= '0;
            proc_out_y <= '0;
            proc_out_index <= '0;
            proc_wr_bank <= 1'b0;
            proc_feat_ready_bank <= 1'b0;
            proc_feat_toggle <= 1'b0;
        end else begin
            if (!proc_active) begin
                if (cfg_done && (cap_toggle_sync[1] != proc_seen_toggle)) begin
                    proc_active <= 1'b1;
                    proc_seen_toggle <= cap_toggle_sync[1];
                    proc_bank <= cap_bank_sync[1];
                    proc_src_valid <= 1'b0;
                    proc_src_done <= 1'b0;
                    proc_src_index <= '0;
                    proc_src_x <= '0;
                    proc_src_y <= '0;
                    proc_out_x <= '0;
                    proc_out_y <= '0;
                    proc_out_index <= '0;
                end
            end else begin
                // Read one source byte, then present it to conv.
                if (!proc_src_done && !proc_src_valid) begin
                    proc_src_data <= proc_bank ? frame1_q : frame0_q;
                    proc_src_valid <= 1'b1;
                end else if (proc_src_valid && conv_s_ready) begin
                    proc_src_valid <= 1'b0;
                    if (proc_src_x == IMG_W-1) begin
                        proc_src_x <= '0;
                        if (proc_src_y == IMG_H-1)
                            proc_src_done <= 1'b1;
                        else
                            proc_src_y <= proc_src_y + 1'b1;
                    end else begin
                        proc_src_x <= proc_src_x + 1'b1;
                    end
                    if (proc_src_index != PIXELS-1)
                        proc_src_index <= proc_src_index + 1'b1;
                end

                // Capture the selected output channel.
                if (conv_m_valid && conv_m_ready) begin
                    if (proc_out_x == OUT_W-1) begin
                        proc_out_x <= '0;
                        if (proc_out_y == OUT_H-1) begin
                            proc_active <= 1'b0;
                            proc_feat_ready_bank <= proc_wr_bank;
                            proc_feat_toggle <= ~proc_feat_toggle;
                            proc_wr_bank <= ~proc_wr_bank;
                        end else begin
                            proc_out_y <= proc_out_y + 1'b1;
                        end
                    end else begin
                        proc_out_x <= proc_out_x + 1'b1;
                    end
                    if (proc_out_index != OUT_PIXELS-1)
                        proc_out_index <= proc_out_index + 1'b1;
                end
            end
        end
    end

    // Keep the feature-map array write in its own clocked block without an
    // asynchronous reset; otherwise Vivado cannot infer block RAM.
    always_ff @(posedge clk) begin
        if (conv_m_valid && conv_m_ready) begin
            if (proc_wr_bank) feat1[proc_out_index] <= conv_m_data[7:0];
            else              feat0[proc_out_index] <= conv_m_data[7:0];
        end
    end

    // ------------------------------------------------------------------
    // HDMI pixel clock: 50 MHz -> 125 MHz serial, 25 MHz pixel.
    // 640x480 @ ~59.5 Hz.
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
    // HDMI read side: feature map 318x238, 2x centered in 640x480.
    // ------------------------------------------------------------------
    logic [9:0] h = '0, v = '0;
    wire region = (h >= 10'd2) && (h < 10'd2 + 2*OUT_W) &&
                  (v >= 10'd2) && (v < 10'd2 + 2*OUT_H);
    wire [8:0] x_src = (h - 10'd2) >> 1;
    wire [7:0] y_src = (v - 10'd2) >> 1;
    wire [16:0] rd_addr;
    logic [7:0] q0, q1;
    logic de_q = 1'b0, hs_q = 1'b1, vs_q = 1'b1;
    logic [2:0] feat_toggle_sync = '0;
    (* ASYNC_REG = "TRUE" *) logic [1:0] feat_bank_sync = '0;
    logic seen_feat_toggle = 1'b0, pending_valid = 1'b0, pending_bank = 1'b0;
    logic display_bank = 1'b0, feat_valid = 1'b0;
    logic [7:0] feat_count = '0;

    assign rd_addr = region ? (17'(y_src) * OUT_W + 17'(x_src)) : 17'd0;

    always_ff @(posedge clk_pix) begin
        q0 <= feat0[rd_addr];
        q1 <= feat1[rd_addr];
    end

    always_ff @(posedge clk_pix) begin
        feat_toggle_sync <= {feat_toggle_sync[1:0], proc_feat_toggle};
        feat_bank_sync   <= {feat_bank_sync[0], proc_feat_ready_bank};

        if (!locked || !rst_n) begin
            h <= '0; v <= '0;
            de_q <= 1'b0; hs_q <= 1'b1; vs_q <= 1'b1;
            seen_feat_toggle <= 1'b0;
            pending_valid <= 1'b0;
            pending_bank <= 1'b0;
            display_bank <= 1'b0;
            feat_valid <= 1'b0;
            feat_count <= '0;
        end else begin
            if (feat_toggle_sync[2] != seen_feat_toggle) begin
                seen_feat_toggle <= feat_toggle_sync[2];
                pending_valid <= 1'b1;
                pending_bank  <= feat_bank_sync[1];
            end

            if (h == 0 && v == 480 && pending_valid) begin
                display_bank <= pending_bank;
                feat_valid   <= 1'b1;
                feat_count   <= feat_count + 1'b1;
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
    wire [23:0] rgb = region && feat_valid ? {gray, gray, gray} : 24'h000000;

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

    assign led = {feat_count >= 2, feat_valid, cfg_done, heartbeat[24]};
endmodule
