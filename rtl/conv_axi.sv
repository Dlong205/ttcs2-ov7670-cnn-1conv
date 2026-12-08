// AXI integration wrapper for the single 3x3 convolution core.
//
// The DMA uses a 32-bit stream in both directions. Grayscale input pixels are
// packed four per word (pixel 0 in TDATA[7:0]); output is four feature channels
// packed one pixel per word (channel 0 in TDATA[7:0]). The wrapper translates
// the frame-level TLAST used by simple-mode AXI DMA into the row-level markers
// used by conv_top and back to one frame-level TLAST for S2MM.
module conv_axi #(
    parameter integer WIDTH = 160,
    parameter integer HEIGHT = 120,
    parameter integer K = 4
) (
    (* X_INTERFACE_INFO = "xilinx.com:signal:clock:1.0 ACLK CLK" *)
    (* X_INTERFACE_PARAMETER = "XIL_INTERFACENAME ACLK, ASSOCIATED_BUSIF S_AXI:S_AXIS_MM2S:M_AXIS_S2MM, ASSOCIATED_RESET ARESETN, FREQ_HZ 50000000" *)
    input  logic         aclk,
    (* X_INTERFACE_INFO = "xilinx.com:signal:reset:1.0 ARESETN RST" *)
    (* X_INTERFACE_PARAMETER = "XIL_INTERFACENAME ARESETN, POLARITY ACTIVE_LOW" *)
    input  logic         aresetn,

    (* X_INTERFACE_PARAMETER = "XIL_INTERFACENAME S_AXI, PROTOCOL AXI4LITE, DATA_WIDTH 32, ADDR_WIDTH 12" *)
    (* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 S_AXI AWADDR" *)
    input  logic [11:0]  s_axi_awaddr,
    (* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 S_AXI AWVALID" *)
    input  logic         s_axi_awvalid,
    (* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 S_AXI AWREADY" *)
    output logic         s_axi_awready,
    (* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 S_AXI WDATA" *)
    input  logic [31:0]  s_axi_wdata,
    (* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 S_AXI WSTRB" *)
    input  logic [3:0]   s_axi_wstrb,
    (* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 S_AXI WVALID" *)
    input  logic         s_axi_wvalid,
    (* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 S_AXI WREADY" *)
    output logic         s_axi_wready,
    (* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 S_AXI BRESP" *)
    output logic [1:0]   s_axi_bresp,
    (* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 S_AXI BVALID" *)
    output logic         s_axi_bvalid,
    (* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 S_AXI BREADY" *)
    input  logic         s_axi_bready,
    (* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 S_AXI ARADDR" *)
    input  logic [11:0]  s_axi_araddr,
    (* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 S_AXI ARVALID" *)
    input  logic         s_axi_arvalid,
    (* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 S_AXI ARREADY" *)
    output logic         s_axi_arready,
    (* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 S_AXI RDATA" *)
    output logic [31:0]  s_axi_rdata,
    (* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 S_AXI RRESP" *)
    output logic [1:0]   s_axi_rresp,
    (* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 S_AXI RVALID" *)
    output logic         s_axi_rvalid,
    (* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 S_AXI RREADY" *)
    input  logic         s_axi_rready,

    (* X_INTERFACE_PARAMETER = "XIL_INTERFACENAME S_AXIS_MM2S, TDATA_NUM_BYTES 4, TDEST_WIDTH 0, TID_WIDTH 0, TUSER_WIDTH 0, HAS_TREADY 1, HAS_TLAST 1, HAS_TKEEP 1" *)
    (* X_INTERFACE_INFO = "xilinx.com:interface:axis:1.0 S_AXIS_MM2S TDATA" *)
    input  logic [31:0]  s_axis_mm2s_tdata,
    (* X_INTERFACE_INFO = "xilinx.com:interface:axis:1.0 S_AXIS_MM2S TKEEP" *)
    input  logic [3:0]   s_axis_mm2s_tkeep,
    (* X_INTERFACE_INFO = "xilinx.com:interface:axis:1.0 S_AXIS_MM2S TLAST" *)
    input  logic         s_axis_mm2s_tlast,
    (* X_INTERFACE_INFO = "xilinx.com:interface:axis:1.0 S_AXIS_MM2S TVALID" *)
    input  logic         s_axis_mm2s_tvalid,
    (* X_INTERFACE_INFO = "xilinx.com:interface:axis:1.0 S_AXIS_MM2S TREADY" *)
    output logic         s_axis_mm2s_tready,

    (* X_INTERFACE_PARAMETER = "XIL_INTERFACENAME M_AXIS_S2MM, TDATA_NUM_BYTES 4, TDEST_WIDTH 0, TID_WIDTH 0, TUSER_WIDTH 0, HAS_TREADY 1, HAS_TLAST 1, HAS_TKEEP 1" *)
    (* X_INTERFACE_INFO = "xilinx.com:interface:axis:1.0 M_AXIS_S2MM TDATA" *)
    output logic [31:0]  m_axis_s2mm_tdata,
    (* X_INTERFACE_INFO = "xilinx.com:interface:axis:1.0 M_AXIS_S2MM TKEEP" *)
    output logic [3:0]   m_axis_s2mm_tkeep,
    (* X_INTERFACE_INFO = "xilinx.com:interface:axis:1.0 M_AXIS_S2MM TLAST" *)
    output logic         m_axis_s2mm_tlast,
    (* X_INTERFACE_INFO = "xilinx.com:interface:axis:1.0 M_AXIS_S2MM TVALID" *)
    output logic         m_axis_s2mm_tvalid,
    (* X_INTERFACE_INFO = "xilinx.com:interface:axis:1.0 M_AXIS_S2MM TREADY" *)
    input  logic         m_axis_s2mm_tready
);
    localparam integer X_W = (WIDTH < 2) ? 1 : $clog2(WIDTH);
    localparam integer Y_W = (HEIGHT < 2) ? 1 : $clog2(HEIGHT);
    localparam integer OUT_WIDTH = WIDTH - 2;
    localparam integer OUT_HEIGHT = HEIGHT - 2;
    localparam integer INPUT_WORDS = (WIDTH * HEIGHT) / 4;
    localparam integer INPUT_WORD_W = (INPUT_WORDS < 2) ? 1 : $clog2(INPUT_WORDS);
    localparam integer OUT_X_W = (OUT_WIDTH < 2) ? 1 : $clog2(OUT_WIDTH);
    localparam integer OUT_Y_W = (OUT_HEIGHT < 2) ? 1 : $clog2(OUT_HEIGHT);

    logic aw_pending, w_pending;
    logic [11:0] awaddr_hold;
    logic [31:0] wdata_hold;
    logic [3:0] wstrb_hold;
    logic [31:0] weight_shadow [0:K*9-1];
    logic [31:0] bias_shadow [0:K-1];
    logic [31:0] control_shadow;
    logic [31:0] read_value;
    logic [11:0] write_addr;
    logic [31:0] write_data;
    logic [3:0] write_strb;
    logic write_fire;
    logic write_error;
    logic [4:0] cfg_shift;
    logic cfg_mode_abs;
    logic cfg_weight_we;
    logic [$clog2(K)-1:0] cfg_weight_filter;
    logic [3:0] cfg_weight_index;
    logic signed [7:0] cfg_weight_data;
    logic cfg_bias_we;
    logic [$clog2(K)-1:0] cfg_bias_filter;
    logic signed [31:0] cfg_bias_data;

    logic [31:0] input_word;
    logic input_word_valid;
    logic [1:0] lane_index;
    logic [INPUT_WORD_W-1:0] input_word_count;
    logic [X_W-1:0] input_x;
    logic [Y_W-1:0] input_y;
    logic [7:0] core_s_tdata;
    logic core_s_tvalid;
    logic core_s_tready;
    logic core_s_tlast;
    logic [K*8-1:0] core_m_tdata;
    logic core_m_tvalid;
    logic core_m_tready;
    logic core_m_tlast;
    logic [OUT_X_W-1:0] output_x;
    logic [OUT_Y_W-1:0] output_y;
    logic core_error;
    logic protocol_error;
    integer i;
    integer b;

    initial begin
        if (K != 4)
            $error("conv_axi DMA wrapper currently requires K=4");
        if ((WIDTH % 4) != 0)
            $error("conv_axi input packer requires WIDTH divisible by four");
        if (((WIDTH * HEIGHT) % 4) != 0)
            $error("conv_axi input frame size must be divisible by four");
    end

    assign s_axi_awready = !aw_pending && !s_axi_bvalid;
    assign s_axi_wready = !w_pending && !s_axi_bvalid;
    assign s_axi_bresp = 2'b00;
    assign s_axi_arready = !s_axi_rvalid;
    assign s_axi_rresp = 2'b00;

    wire aw_take = s_axi_awvalid && s_axi_awready;
    wire w_take = s_axi_wvalid && s_axi_wready;
    always_comb begin
        write_fire = (aw_pending || aw_take) && (w_pending || w_take) && !s_axi_bvalid;
        write_addr = aw_pending ? awaddr_hold : s_axi_awaddr;
        write_data = w_pending ? wdata_hold : s_axi_wdata;
        write_strb = w_pending ? wstrb_hold : s_axi_wstrb;
    end

    always_comb begin
        read_value = 32'h0000_0000;
        if (s_axi_araddr[11:2] < K*9)
            read_value = weight_shadow[s_axi_araddr[11:2]];
        else if ((s_axi_araddr[11:2] >= 10'h040) && (s_axi_araddr[11:2] < 10'h040 + K))
            read_value = bias_shadow[s_axi_araddr[11:2] - 10'h040];
        else if (s_axi_araddr[11:2] == 10'h050)
            read_value = control_shadow;
        else if (s_axi_araddr[11:2] == 10'h051)
            read_value = {29'b0, protocol_error, core_error, (protocol_error | core_error)};
    end

    assign core_s_tdata = input_word[lane_index*8 +: 8];
    assign core_s_tvalid = input_word_valid;
    assign core_s_tlast = (input_x == WIDTH-1);
    assign core_m_tready = m_axis_s2mm_tready;
    assign m_axis_s2mm_tdata = core_m_tdata;
    assign m_axis_s2mm_tkeep = 4'hf;
    assign m_axis_s2mm_tvalid = core_m_tvalid;
    assign m_axis_s2mm_tlast = core_m_tvalid &&
                               (output_x == OUT_WIDTH-1) &&
                               (output_y == OUT_HEIGHT-1);
    assign s_axis_mm2s_tready = !input_word_valid;

    conv_top #(.WIDTH(WIDTH), .HEIGHT(HEIGHT), .K(K)) conv_core (
        .clk(aclk),
        .rst(!aresetn),
        .s_axis_tdata(core_s_tdata),
        .s_axis_tvalid(core_s_tvalid),
        .s_axis_tready(core_s_tready),
        .s_axis_tlast(core_s_tlast),
        .m_axis_tdata(core_m_tdata),
        .m_axis_tvalid(core_m_tvalid),
        .m_axis_tready(core_m_tready),
        .m_axis_tlast(core_m_tlast),
        .cfg_weight_we(cfg_weight_we),
        .cfg_weight_filter(cfg_weight_filter),
        .cfg_weight_index(cfg_weight_index),
        .cfg_weight_data(cfg_weight_data),
        .cfg_bias_we(cfg_bias_we),
        .cfg_bias_filter(cfg_bias_filter),
        .cfg_bias_data(cfg_bias_data),
        .cfg_shift(cfg_shift),
        .cfg_mode_abs(cfg_mode_abs),
        .error_sticky(core_error)
    );

    always_ff @(posedge aclk) begin
        if (!aresetn) begin
            aw_pending <= 1'b0;
            w_pending <= 1'b0;
            awaddr_hold <= '0;
            wdata_hold <= '0;
            wstrb_hold <= '0;
            s_axi_bvalid <= 1'b0;
            s_axi_rvalid <= 1'b0;
            s_axi_rdata <= '0;
            input_word <= '0;
            input_word_valid <= 1'b0;
            lane_index <= '0;
            input_word_count <= '0;
            input_x <= '0;
            input_y <= '0;
            output_x <= '0;
            output_y <= '0;
            protocol_error <= 1'b0;
            cfg_shift <= 5'd3;
            cfg_mode_abs <= 1'b1;
            cfg_weight_we <= 1'b0;
            cfg_weight_filter <= '0;
            cfg_weight_index <= '0;
            cfg_weight_data <= '0;
            cfg_bias_we <= 1'b0;
            cfg_bias_filter <= '0;
            cfg_bias_data <= '0;
            control_shadow <= 32'h0000_0103;
            for (i = 0; i < K*9; i = i + 1)
                weight_shadow[i] <= '0;
            for (i = 0; i < K; i = i + 1)
                bias_shadow[i] <= '0;
        end else begin
            cfg_weight_we <= 1'b0;
            cfg_bias_we <= 1'b0;

            if (s_axi_bvalid && s_axi_bready)
                s_axi_bvalid <= 1'b0;
            if (s_axi_rvalid && s_axi_rready)
                s_axi_rvalid <= 1'b0;
            if (s_axi_arvalid && s_axi_arready) begin
                s_axi_rdata <= read_value;
                s_axi_rvalid <= 1'b1;
            end

            if (write_fire) begin
                s_axi_bvalid <= 1'b1;
                aw_pending <= 1'b0;
                w_pending <= 1'b0;
                if (write_addr[1:0] != 2'b00) begin
                    protocol_error <= 1'b1;
                end else if (write_addr[11:2] < K*9) begin
                    if (write_strb[0]) begin
                        weight_shadow[write_addr[11:2]] <= write_data;
                        cfg_weight_we <= 1'b1;
                        cfg_weight_filter <= write_addr[11:2] / 9;
                        cfg_weight_index <= write_addr[11:2] % 9;
                        cfg_weight_data <= write_data[7:0];
                    end
                end else if ((write_addr[11:2] >= 10'h040) &&
                             (write_addr[11:2] < 10'h040 + K)) begin
                    for (b = 0; b < 4; b = b + 1)
                        if (write_strb[b])
                            bias_shadow[write_addr[11:2] - 10'h040][b*8 +: 8]
                                <= write_data[b*8 +: 8];
                    cfg_bias_we <= 1'b1;
                    cfg_bias_filter <= write_addr[11:2] - 10'h040;
                    cfg_bias_data <= write_data;
                end else if (write_addr[11:2] == 10'h050) begin
                    for (b = 0; b < 4; b = b + 1)
                        if (write_strb[b])
                            control_shadow[b*8 +: 8] <= write_data[b*8 +: 8];
                    cfg_shift <= write_data[4:0];
                    cfg_mode_abs <= write_data[8];
                end else if (write_addr[11:2] == 10'h051) begin
                    // Status is intentionally read-only; reset clears sticky errors.
                end else begin
                    protocol_error <= 1'b1;
                end
            end else begin
                if (aw_take) begin
                    aw_pending <= 1'b1;
                    awaddr_hold <= s_axi_awaddr;
                end
                if (w_take) begin
                    w_pending <= 1'b1;
                    wdata_hold <= s_axi_wdata;
                    wstrb_hold <= s_axi_wstrb;
                end
            end

            if (s_axis_mm2s_tvalid && s_axis_mm2s_tready) begin
                input_word <= s_axis_mm2s_tdata;
                input_word_valid <= 1'b1;
                lane_index <= 2'd0;
                if (s_axis_mm2s_tkeep != 4'hf)
                    protocol_error <= 1'b1;
                if (s_axis_mm2s_tlast != (input_word_count == INPUT_WORDS-1))
                    protocol_error <= 1'b1;
                if (input_word_count == INPUT_WORDS-1)
                    input_word_count <= '0;
                else
                    input_word_count <= input_word_count + 1'b1;
            end

            if (input_word_valid && core_s_tready) begin
                if (input_x == WIDTH-1) begin
                    input_x <= '0;
                    if (input_y == HEIGHT-1)
                        input_y <= '0;
                    else
                        input_y <= input_y + 1'b1;
                end else begin
                    input_x <= input_x + 1'b1;
                end
                if (lane_index == 2'd3) begin
                    lane_index <= '0;
                    input_word_valid <= 1'b0;
                end else begin
                    lane_index <= lane_index + 1'b1;
                end
            end

            if (core_m_tvalid && core_m_tready) begin
                if (core_m_tlast != (output_x == OUT_WIDTH-1))
                    protocol_error <= 1'b1;
                if (output_x == OUT_WIDTH-1) begin
                    output_x <= '0;
                    if (output_y == OUT_HEIGHT-1)
                        output_y <= '0;
                    else
                        output_y <= output_y + 1'b1;
                end else begin
                    output_x <= output_x + 1'b1;
                end
            end
        end
    end
endmodule
