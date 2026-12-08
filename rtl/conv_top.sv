// Single-layer streaming Conv2D 3x3. Input tlast marks each input row;
// output tlast marks each valid output row. Configure weights/biases between
// frames through the lightweight register-write sideband; an AXI-Lite bridge
// can be added at system integration without changing this datapath.
module conv_top #(
    parameter integer WIDTH = 32,
    parameter integer HEIGHT = 32,
    parameter integer K = 4,
    parameter integer X_W = (WIDTH < 2) ? 1 : $clog2(WIDTH),
    parameter integer Y_W = (HEIGHT < 2) ? 1 : $clog2(HEIGHT),
    parameter integer FILTER_W = (K < 2) ? 1 : $clog2(K)
) (
    input  logic                    clk,
    input  logic                    rst,

    input  logic [7:0]              s_axis_tdata,
    input  logic                    s_axis_tvalid,
    output logic                    s_axis_tready,
    input  logic                    s_axis_tlast,

    output logic [K*8-1:0]          m_axis_tdata,
    output logic                    m_axis_tvalid,
    input  logic                    m_axis_tready,
    output logic                    m_axis_tlast,

    input  logic                    cfg_weight_we,
    input  logic [FILTER_W-1:0]     cfg_weight_filter,
    input  logic [3:0]              cfg_weight_index,
    input  logic signed [7:0]       cfg_weight_data,
    input  logic                    cfg_bias_we,
    input  logic [FILTER_W-1:0]     cfg_bias_filter,
    input  logic signed [31:0]      cfg_bias_data,
    input  logic [4:0]              cfg_shift,
    input  logic                    cfg_mode_abs,

    output logic                    error_sticky
);
    logic [7:0] row_1;
    logic [7:0] row_2;
    logic [71:0] window_pixels;
    logic [Y_W-1:0] y_count;
    logic accept_pixel;
    logic window_valid;
    logic expected_input_last;
    logic output_stage_ready;
    logic mac_stage_ready;
    logic mac_stage_valid;
    logic mac_stage_last;
    logic [4:0] shift_stage;
    logic mode_abs_stage;
    logic [K-1:0] mac_overflow;
    logic [K*8-1:0] result_comb;
    logic [71:0] weight_flat [0:K-1];
    logic signed [31:0] bias_mem [0:K-1];
    logic signed [39:0] acc [0:K-1];
    logic signed [39:0] acc_stage [0:K-1];
    logic [7:0] result_channel [0:K-1];
    integer cfg_i;
    genvar k;
    localparam [X_W-1:0] FIRST_VALID_X = 2;
    localparam [Y_W-1:0] FIRST_VALID_Y = 2;
    localparam [X_W-1:0] LAST_X = WIDTH-1;
    localparam [Y_W-1:0] LAST_Y = HEIGHT-1;

    logic [X_W-1:0] x_count_param;

    assign output_stage_ready = !m_axis_tvalid || m_axis_tready;
    assign mac_stage_ready = !mac_stage_valid || output_stage_ready;
    assign s_axis_tready = mac_stage_ready;
    assign accept_pixel = s_axis_tvalid && s_axis_tready;
    assign window_valid = accept_pixel && (x_count_param >= FIRST_VALID_X)
                                      && (y_count >= FIRST_VALID_Y);
    assign expected_input_last = (x_count_param == LAST_X);

    line_buffer #(.WIDTH(WIDTH), .X_W(X_W)) rows (
        .clk(clk), .ce(accept_pixel), .x(x_count_param), .pixel(s_axis_tdata),
        .row_1(row_1), .row_2(row_2)
    );

    window_3x3 #(.WIDTH(WIDTH), .X_W(X_W)) window_gen (
        .clk(clk), .rst(rst), .ce(accept_pixel), .x(x_count_param),
        .pixel(s_axis_tdata), .row_1(row_1), .row_2(row_2),
        .pixels(window_pixels)
    );

    generate
        for (k = 0; k < K; k = k + 1) begin : g_filter
            logic [71:0] weights_for_filter;
            integer wi;
            always_comb begin
                for (wi = 0; wi < 9; wi = wi + 1)
                    weights_for_filter[wi*8 +: 8] = weight_flat[k][wi*8 +: 8];
            end

            mac_3x3 mac (
                .pixels(window_pixels), .weights(weights_for_filter),
                .bias(bias_mem[k]), .acc(acc[k]),
                .overflow_32(mac_overflow[k])
            );
            post_process post (
                .acc(acc_stage[k]), .shift(shift_stage), .mode_abs(mode_abs_stage),
                .result(result_channel[k])
            );
            always_comb result_comb[k*8 +: 8] = result_channel[k];
        end
    endgenerate

    always_ff @(posedge clk) begin
        if (rst) begin
            x_count_param <= '0;
            y_count <= '0;
            m_axis_tdata <= '0;
            m_axis_tvalid <= 1'b0;
            m_axis_tlast <= 1'b0;
            mac_stage_valid <= 1'b0;
            mac_stage_last <= 1'b0;
            shift_stage <= 5'd1;
            mode_abs_stage <= 1'b0;
            error_sticky <= 1'b0;
            for (cfg_i = 0; cfg_i < K*9; cfg_i = cfg_i + 1)
                weight_flat[cfg_i/9][(cfg_i%9)*8 +: 8] <= '0;
            for (cfg_i = 0; cfg_i < K; cfg_i = cfg_i + 1)
                bias_mem[cfg_i] <= '0;
        end else begin
            if (cfg_weight_we) begin
                if ((cfg_weight_filter < K) && (cfg_weight_index < 4'd9))
                    weight_flat[cfg_weight_filter][cfg_weight_index*8 +: 8]
                        <= cfg_weight_data;
                else
                    error_sticky <= 1'b1;
            end
            if (cfg_bias_we) begin
                if (cfg_bias_filter < K)
                    bias_mem[cfg_bias_filter] <= cfg_bias_data;
                else
                    error_sticky <= 1'b1;
            end

            if (output_stage_ready) begin
                if (mac_stage_valid) begin
                    m_axis_tdata <= result_comb;
                    m_axis_tvalid <= 1'b1;
                    m_axis_tlast <= mac_stage_last;
                end else begin
                    m_axis_tvalid <= 1'b0;
                end
            end

            if (mac_stage_ready) begin
                mac_stage_valid <= window_valid;
                if (window_valid) begin
                    for (cfg_i = 0; cfg_i < K; cfg_i = cfg_i + 1)
                        acc_stage[cfg_i] <= acc[cfg_i];
                    mac_stage_last <= expected_input_last;
                    shift_stage <= cfg_shift;
                    mode_abs_stage <= cfg_mode_abs;
                    if ((cfg_shift == 0) || (|mac_overflow))
                        error_sticky <= 1'b1;
                end
            end

            if (accept_pixel) begin
                if (s_axis_tlast != expected_input_last)
                    error_sticky <= 1'b1;

                if (expected_input_last) begin
                    x_count_param <= '0;
                    if (y_count == LAST_Y)
                        y_count <= '0;
                    else
                        y_count <= y_count + 1'b1;
                end else begin
                    x_count_param <= x_count_param + 1'b1;
                end

            end
        end
    end
endmodule
