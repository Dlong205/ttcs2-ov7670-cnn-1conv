module tb_conv_case #(
    parameter integer WIDTH = 32,
    parameter integer HEIGHT = 32,
    parameter integer K = 4,
    parameter integer SHIFT = 3,
    parameter integer MODE_ABS = 1,
    parameter string BANK = "edge_abs",
    parameter string VECTOR_ROOT = "vectors"
) (
    output logic done
);
    localparam integer PIXELS = WIDTH * HEIGHT;
    localparam integer OUT_W = WIDTH - 2;
    localparam integer OUT_H = HEIGHT - 2;
    localparam integer OUT_PIXELS = OUT_W * OUT_H;
    localparam integer FILTER_W = (K < 2) ? 1 : $clog2(K);

    logic clk = 1'b0;
    logic rst = 1'b1;
    logic [7:0] s_data = '0;
    logic s_valid = 1'b0;
    logic s_ready;
    logic s_last = 1'b0;
    logic [K*8-1:0] m_data;
    logic m_valid;
    logic m_ready = 1'b1;
    logic m_last;
    logic cfg_weight_we = 1'b0;
    logic [FILTER_W-1:0] cfg_weight_filter = '0;
    logic [3:0] cfg_weight_index = '0;
    logic signed [7:0] cfg_weight_data = '0;
    logic cfg_bias_we = 1'b0;
    logic [FILTER_W-1:0] cfg_bias_filter = '0;
    logic signed [31:0] cfg_bias_data = '0;
    logic [4:0] cfg_shift = 5'(SHIFT);
    logic cfg_mode_abs = (MODE_ABS != 0);
    logic error_sticky;

    logic [7:0] weight_mem [0:K*9-1];
    logic [31:0] bias_mem [0:K-1];
    logic [7:0] input_mem [0:PIXELS-1];
    logic [K*8-1:0] expected_mem [0:OUT_PIXELS-1];
    string sample_names [0:7];
    string file_name;
    integer out_count = 0;
    integer cycle_count = 0;
    integer sample_index;
    integer i;
    logic compare_enable = 1'b0;
    logic stall_pending = 1'b0;
    logic [K*8-1:0] stalled_data;
    logic stalled_last;
    logic accepted;

    always #5 clk = ~clk;

    conv_top #(.WIDTH(WIDTH), .HEIGHT(HEIGHT), .K(K)) dut (
        .clk(clk), .rst(rst),
        .s_axis_tdata(s_data), .s_axis_tvalid(s_valid),
        .s_axis_tready(s_ready), .s_axis_tlast(s_last),
        .m_axis_tdata(m_data), .m_axis_tvalid(m_valid),
        .m_axis_tready(m_ready), .m_axis_tlast(m_last),
        .cfg_weight_we(cfg_weight_we),
        .cfg_weight_filter(cfg_weight_filter),
        .cfg_weight_index(cfg_weight_index),
        .cfg_weight_data(cfg_weight_data),
        .cfg_bias_we(cfg_bias_we), .cfg_bias_filter(cfg_bias_filter),
        .cfg_bias_data(cfg_bias_data), .cfg_shift(cfg_shift),
        .cfg_mode_abs(cfg_mode_abs), .error_sticky(error_sticky)
    );

    // Deterministic output stalls exercise AXI-Stream backpressure.
    always @(negedge clk) begin
        if (rst) begin
            m_ready = 1'b1;
        end else begin
            cycle_count = cycle_count + 1;
            m_ready = ((cycle_count % 13) >= 4);
        end
    end

    // Check data stability during a stall, each output value, and row tlast.
    always @(posedge clk) begin
        if (rst) begin
            out_count <= 0;
            stall_pending <= 1'b0;
        end else begin
            if (stall_pending &&
                (!m_valid || (m_data !== stalled_data) || (m_last !== stalled_last)))
                $fatal(1, "%s: AXI output changed while stalled", BANK);

            stall_pending <= m_valid && !m_ready;
            if (m_valid && !m_ready) begin
                stalled_data <= m_data;
                stalled_last <= m_last;
            end

            if (compare_enable && m_valid && m_ready) begin
                if (out_count >= OUT_PIXELS)
                    $fatal(1, "%s: too many output pixels", BANK);
                for (integer ch = 0; ch < K; ch = ch + 1) begin
                    if (m_data[ch*8 +: 8] !==
                        expected_mem[out_count][(K-1-ch)*8 +: 8])
                        $fatal(1,
                            "%s %0dx%0d: pixel %0d channel %0d mismatch, RTL=%02x golden=%02x",
                            BANK, WIDTH, HEIGHT, out_count, ch,
                            m_data[ch*8 +: 8],
                            expected_mem[out_count][(K-1-ch)*8 +: 8]);
                end
                if (m_last !== ((out_count % OUT_W) == OUT_W-1))
                    $fatal(1, "%s: output tlast mismatch at pixel %0d", BANK, out_count);
                out_count <= out_count + 1;
            end
        end
    end

    task automatic load_configuration;
        begin
            file_name = $sformatf("%s/%s/weights.hex", VECTOR_ROOT, BANK);
            $readmemh(file_name, weight_mem);
            file_name = $sformatf("%s/%s/bias.hex", VECTOR_ROOT, BANK);
            $readmemh(file_name, bias_mem);

            for (i = 0; i < K*9; i = i + 1) begin
                @(negedge clk);
                cfg_weight_filter = FILTER_W'(i / 9);
                cfg_weight_index = 4'(i % 9);
                cfg_weight_data = $signed(weight_mem[i]);
                cfg_weight_we = 1'b1;
                @(posedge clk);
            end
            @(negedge clk);
            cfg_weight_we = 1'b0;

            for (i = 0; i < K; i = i + 1) begin
                @(negedge clk);
                cfg_bias_filter = FILTER_W'(i);
                cfg_bias_data = $signed(bias_mem[i]);
                cfg_bias_we = 1'b1;
                @(posedge clk);
            end
            @(negedge clk);
            cfg_bias_we = 1'b0;
        end
    endtask

    task automatic run_one_image(input string name);
        string input_path;
        string output_path;
        begin
            input_path = $sformatf("%s/inputs/%s.hex", VECTOR_ROOT, name);
            output_path = $sformatf("%s/%s/outputs/%s.hex", VECTOR_ROOT, BANK, name);
            $readmemh(input_path, input_mem);
            $readmemh(output_path, expected_mem);

            @(negedge clk);
            out_count = 0;
            compare_enable = 1'b1;
            for (sample_index = 0; sample_index < PIXELS; sample_index = sample_index + 1) begin
                @(negedge clk);
                s_data = input_mem[sample_index];
                s_last = ((sample_index % WIDTH) == WIDTH-1);
                s_valid = 1'b1;
                do begin
                    @(posedge clk);
                    accepted = s_ready;
                end while (!accepted);
            end

            @(negedge clk);
            s_valid = 1'b0;
            s_last = 1'b0;
            wait (out_count == OUT_PIXELS);
            @(negedge clk);
            compare_enable = 1'b0;
            if (error_sticky)
                $fatal(1, "%s: DUT raised error_sticky", BANK);
            $display("PASS %s %0dx%0d %s: %0d output pixels, %0d channel values",
                BANK, WIDTH, HEIGHT, name, OUT_PIXELS, OUT_PIXELS*K);
        end
    endtask

    initial begin
        done = 1'b0;
        sample_names[0] = "gradient_x";
        sample_names[1] = "gradient_y";
        sample_names[2] = "vertical_edge";
        sample_names[3] = "horizontal_edge";
        sample_names[4] = "diagonal_edge";
        sample_names[5] = "checkerboard";
        sample_names[6] = "impulse";
        sample_names[7] = "random_seed_20261119";

        repeat (4) @(posedge clk);
        @(negedge clk);
        rst = 1'b0;
        load_configuration();

        for (integer s = 0; s < 8; s = s + 1)
            run_one_image(sample_names[s]);

        done = 1'b1;
    end
endmodule

module tb_conv_top;
    logic done_edge_32;
    logic done_gaussian_32;
    logic done_edge_7x5;

    tb_conv_case #(
        .WIDTH(32), .HEIGHT(32), .K(4), .SHIFT(3), .MODE_ABS(1),
        .BANK("edge_abs"), .VECTOR_ROOT("vectors")
    ) edge_32 (.done(done_edge_32));

    tb_conv_case #(
        .WIDTH(32), .HEIGHT(32), .K(1), .SHIFT(4), .MODE_ABS(0),
        .BANK("gaussian_relu"), .VECTOR_ROOT("vectors")
    ) gaussian_32 (.done(done_gaussian_32));

    tb_conv_case #(
        .WIDTH(7), .HEIGHT(5), .K(4), .SHIFT(3), .MODE_ABS(1),
        .BANK("edge_abs"), .VECTOR_ROOT("sim/vectors_7x5/vectors")
    ) edge_7x5 (.done(done_edge_7x5));

    initial begin
        wait (done_edge_32 && done_gaussian_32 && done_edge_7x5);
        $display("ALL B2 RTL/GOLDEN COMPARISONS PASSED");
        $finish;
    end

    initial begin
        #20000000;
        $fatal(1, "B2 simulation timeout");
    end
endmodule
