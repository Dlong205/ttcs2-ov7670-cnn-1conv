// PL-only board checksum test for Conv 3x3 + Max-pool 2x2.
//
// A deterministic 320x240 grayscale test image is generated in PL, passed
// through the same conv_top and maxpool_2x2 RTL used by the camera design,
// and two running checksums are compared against golden values:
//   - conv output 318x238 x 4 channels
//   - pooled output 159x119 x 4 channels
//
// LED1 = done, LED2 = conv checksum pass, LED3 = pool checksum pass.
// No PS, DDR, camera or HDMI is used.
module ov7670_checksum_top (
    input  logic       clk,
    input  logic       rst_n,
    output logic [3:0] led
);

    localparam int IMG_W = 320;
    localparam int IMG_H = 240;
    localparam int OUT_W = IMG_W - 2;
    localparam int OUT_H = IMG_H - 2;
    localparam logic [31:0] CONV_EXPECTED = 32'hDFC43CE5;
    localparam logic [31:0] POOL_EXPECTED = 32'h748EAB5F;

    function automatic logic [7:0] test_pixel(
        input logic [8:0] x,
        input logic [7:0] y
    );
        logic [31:0] v;
        v = 32'(x) * 32'd7 + 32'(y) * 32'd13 +
            (32'((x >> 3) ^ (y >> 4)) * 32'd17);
        test_pixel = v[7:0];
    endfunction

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

    logic [5:0] cfg_count;
    logic       cfg_active, cfg_done, conv_rst;
    logic       cfg_weight_we;
    logic [1:0] cfg_weight_filter;
    logic [3:0] cfg_weight_index;
    logic signed [7:0] cfg_weight_data;
    logic       cfg_bias_we;
    logic [1:0] cfg_bias_filter;
    logic signed [31:0] cfg_bias_data;
    logic [4:0] cfg_shift;
    logic       cfg_mode_abs;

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

    // Deterministic source stream.
    logic       src_active, src_done;
    logic [8:0] src_x;
    logic [7:0] src_y;
    wire [7:0]  src_data = test_pixel(src_x, src_y);
    wire        src_last = (src_x == IMG_W-1);
    wire        src_ready;
    wire [31:0] conv_m_data;
    wire        conv_m_valid, conv_m_last, conv_m_ready;
    wire [31:0] pool_m_data;
    wire        pool_m_valid, pool_m_ready, pool_m_last;
    logic [3:0] led_r;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            src_active <= 1'b0;
            src_done <= 1'b0;
            src_x <= '0;
            src_y <= '0;
        end else if (cfg_done && !src_active && !src_done) begin
            src_active <= 1'b1;
            src_x <= '0;
            src_y <= '0;
        end else if (src_active && src_ready) begin
            if (src_x == IMG_W-1) begin
                src_x <= '0;
                if (src_y == IMG_H-1) begin
                    src_active <= 1'b0;
                    src_done <= 1'b1;
                end else begin
                    src_y <= src_y + 1'b1;
                end
            end else begin
                src_x <= src_x + 1'b1;
            end
        end
    end

    conv_top #(.WIDTH(IMG_W), .HEIGHT(IMG_H), .K(4)) u_conv (
        .clk(clk),
        .rst(conv_rst),
        .s_axis_tdata(src_data),
        .s_axis_tvalid(src_active),
        .s_axis_tready(src_ready),
        .s_axis_tlast(src_last),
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
        .error_sticky()
    );

    wire pool_s_ready;
    assign conv_m_ready = pool_s_ready;
    assign pool_m_ready = !led_r[1];

    maxpool_2x2 #(.WIDTH(OUT_W), .HEIGHT(OUT_H), .DATA_W(32)) u_pool (
        .clk(clk),
        .rst(conv_rst),
        .s_axis_tdata(conv_m_data),
        .s_axis_tvalid(conv_m_valid),
        .s_axis_tready(pool_s_ready),
        .s_axis_tlast(conv_m_last),
        .m_axis_tdata(pool_m_data),
        .m_axis_tvalid(pool_m_valid),
        .m_axis_tready(pool_m_ready),
        .m_axis_tlast(pool_m_last)
    );

    function automatic logic [31:0] checksum_byte(
        input logic [31:0] cs,
        input logic [7:0]  b
    );
        checksum_byte = cs * 32'd33 + 32'(b);
    endfunction

    function automatic logic [31:0] checksum_word(
        input logic [31:0] cs,
        input logic [31:0] w
    );
        logic [31:0] c;
        c = checksum_byte(cs, w[7:0]);
        c = checksum_byte(c, w[15:8]);
        c = checksum_byte(c, w[23:16]);
        c = checksum_byte(c, w[31:24]);
        checksum_word = c;
    endfunction

    logic [31:0] conv_cs, pool_cs;
    logic [8:0]  pool_x;
    logic [7:0]  pool_y;
    logic        pool_done;

    wire conv_beat = conv_m_valid && conv_m_ready;
    wire pool_beat = pool_m_valid && pool_m_ready;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            conv_cs <= '0;
            pool_cs <= '0;
            pool_x <= '0;
            pool_y <= '0;
            pool_done <= 1'b0;
            led_r <= 4'b0000;
        end else begin
            if (conv_beat)
                conv_cs <= checksum_word(conv_cs, conv_m_data);
            if (pool_beat) begin
                pool_cs <= checksum_word(pool_cs, pool_m_data);
                if (pool_x == 9'd158) begin
                    pool_x <= '0;
                    if (pool_y == 8'd118)
                        pool_done <= 1'b1;
                    else
                        pool_y <= pool_y + 1'b1;
                end else begin
                    pool_x <= pool_x + 1'b1;
                end
            end

            if (pool_done) begin
                led_r[1] <= 1'b1;
                led_r[2] <= (conv_cs == CONV_EXPECTED);
                led_r[3] <= (pool_cs == POOL_EXPECTED);
            end
        end
    end

    logic [24:0] heartbeat = '0;
    always_ff @(posedge clk) heartbeat <= heartbeat + 1'b1;
    assign led = {led_r[3:1], heartbeat[24]};

endmodule
