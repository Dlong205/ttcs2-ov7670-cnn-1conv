module tb_conv_axi_case #(
    parameter integer WIDTH = 32,
    parameter integer HEIGHT = 32,
    parameter string VECTOR_ROOT = "vectors",
    parameter integer TEST_CAMERA = 0
) (
    output logic done
);
    localparam integer PIXELS = WIDTH * HEIGHT;
    localparam integer OUT_W = WIDTH - 2;
    localparam integer OUT_H = HEIGHT - 2;
    localparam integer OUT_PIXELS = OUT_W * OUT_H;

    logic clk = 1'b0;
    logic aresetn = 1'b0;
    logic [11:0] awaddr = '0;
    logic awvalid = 1'b0;
    logic awready;
    logic [31:0] wdata = '0;
    logic [3:0] wstrb = 4'hf;
    logic wvalid = 1'b0;
    logic wready;
    logic [1:0] bresp;
    logic bvalid;
    logic bready = 1'b0;
    logic [11:0] araddr = '0;
    logic arvalid = 1'b0;
    logic arready;
    logic [31:0] rdata;
    logic [1:0] rresp;
    logic rvalid;
    logic rready = 1'b0;
    logic [31:0] s_tdata = '0;
    logic [3:0] s_tkeep = 4'hf;
    logic s_tlast = 1'b0;
    logic s_tvalid = 1'b0;
    logic s_tready;
    logic [31:0] m_tdata;
    logic [3:0] m_tkeep;
    logic m_tlast;
    logic m_tvalid;
    logic m_tready = 1'b1;

    logic [7:0] weights [0:35];
    logic [31:0] biases [0:3];
    logic [7:0] input_mem [0:PIXELS-1];
    logic [31:0] expected_mem [0:OUT_PIXELS-1];
    string image_name;
    string input_path;
    string output_path;
    integer out_count = 0;
    integer cycles = 0;
    integer i;
    integer ch;
    logic [31:0] readback;

    always #5 clk = ~clk;

    conv_axi #(.WIDTH(WIDTH), .HEIGHT(HEIGHT), .K(4)) dut (
        .aclk(clk), .aresetn(aresetn),
        .s_axi_awaddr(awaddr), .s_axi_awvalid(awvalid), .s_axi_awready(awready),
        .s_axi_wdata(wdata), .s_axi_wstrb(wstrb), .s_axi_wvalid(wvalid),
        .s_axi_wready(wready), .s_axi_bresp(bresp), .s_axi_bvalid(bvalid),
        .s_axi_bready(bready), .s_axi_araddr(araddr), .s_axi_arvalid(arvalid),
        .s_axi_arready(arready), .s_axi_rdata(rdata), .s_axi_rresp(rresp),
        .s_axi_rvalid(rvalid), .s_axi_rready(rready),
        .s_axis_mm2s_tdata(s_tdata), .s_axis_mm2s_tkeep(s_tkeep),
        .s_axis_mm2s_tlast(s_tlast), .s_axis_mm2s_tvalid(s_tvalid),
        .s_axis_mm2s_tready(s_tready),
        .m_axis_s2mm_tdata(m_tdata), .m_axis_s2mm_tkeep(m_tkeep),
        .m_axis_s2mm_tlast(m_tlast), .m_axis_s2mm_tvalid(m_tvalid),
        .m_axis_s2mm_tready(m_tready)
    );

    always @(negedge clk) begin
        if (!aresetn) begin
            m_tready = 1'b1;
        end else begin
            cycles = cycles + 1;
            m_tready = ((cycles % 17) >= 5);
        end
    end

    always @(posedge clk) begin
        if (aresetn && m_tvalid && m_tready) begin
            if (out_count >= OUT_PIXELS)
                $fatal(1, "too many AXI-wrapper output pixels");
            if (m_tkeep !== 4'hf)
                $fatal(1, "AXI-wrapper output TKEEP is not full");
            for (integer k = 0; k < 4; k = k + 1) begin
                if (m_tdata[k*8 +: 8] !== expected_mem[out_count][31-k*8 -: 8])
                    $fatal(1, "AXI wrapper pixel %0d channel %0d mismatch: got %02x expected %02x",
                           out_count, k, m_tdata[k*8 +: 8],
                           expected_mem[out_count][31-k*8 -: 8]);
            end
            if (m_tlast !== (out_count == OUT_PIXELS-1))
                $fatal(1, "AXI-wrapper TLAST must mark only the final frame pixel (%0d)", out_count);
            out_count <= out_count + 1;
        end
    end

    task automatic axi_write(input logic [11:0] address, input logic [31:0] value);
        begin
            @(negedge clk);
            awaddr = address;
            awvalid = 1'b1;
            do @(posedge clk); while (!awready);
            @(negedge clk);
            awvalid = 1'b0;
            repeat (2) @(negedge clk);
            wdata = value;
            wstrb = 4'hf;
            wvalid = 1'b1;
            do @(posedge clk); while (!wready);
            @(negedge clk);
            wvalid = 1'b0;
            wait (bvalid);
            if (bresp != 2'b00)
                $fatal(1, "AXI write response error at %03x", address);
            bready = 1'b1;
            @(posedge clk);
            @(negedge clk);
            bready = 1'b0;
        end
    endtask

    task automatic axi_read(input logic [11:0] address, output logic [31:0] value);
        begin
            @(negedge clk);
            araddr = address;
            arvalid = 1'b1;
            do @(posedge clk); while (!arready);
            @(negedge clk);
            arvalid = 1'b0;
            wait (rvalid);
            value = rdata;
            if (rresp != 2'b00)
                $fatal(1, "AXI read response error at %03x", address);
            rready = 1'b1;
            @(posedge clk);
            @(negedge clk);
            rready = 1'b0;
        end
    endtask

    task automatic send_image(input string name);
        begin
            image_name = name;
            input_path = $sformatf("%s/inputs/%s.hex", VECTOR_ROOT, image_name);
            output_path = $sformatf("%s/edge_abs/outputs/%s.hex", VECTOR_ROOT, image_name);
            $readmemh(input_path, input_mem);
            $readmemh(output_path, expected_mem);
            out_count = 0;
            for (integer p = 0; p < PIXELS; p = p + 4) begin
                @(negedge clk);
                s_tdata = {input_mem[p+3], input_mem[p+2], input_mem[p+1], input_mem[p]};
                s_tlast = (p == PIXELS-4);
                s_tvalid = 1'b1;
                do @(posedge clk); while (!s_tready);
            end
            @(negedge clk);
            s_tvalid = 1'b0;
            s_tlast = 1'b0;
            wait (out_count == OUT_PIXELS);
            @(negedge clk);
            if (dut.protocol_error || dut.core_error)
                $fatal(1, "AXI wrapper reports an error after %s", image_name);
            $display("PASS AXI wrapper %s: %0d output words; frame TLAST, config AXI-Lite, packer and stalls verified",
                     image_name, OUT_PIXELS);
        end
    endtask

    initial begin
        done = 1'b0;
        $readmemh($sformatf("%s/edge_abs/weights.hex", VECTOR_ROOT), weights);
        $readmemh($sformatf("%s/edge_abs/bias.hex", VECTOR_ROOT), biases);
        repeat (6) @(posedge clk);
        @(negedge clk);
        aresetn = 1'b1;

        for (i = 0; i < 36; i = i + 1)
            axi_write(i*4, {24'h0, weights[i]});
        for (i = 0; i < 4; i = i + 1)
            axi_write(12'h100 + i*4, biases[i]);
        axi_write(12'h140, 32'h0000_0103);

        axi_read(12'h010, readback);
        if (readback[7:0] !== weights[4])
            $fatal(1, "AXI weight register readback mismatch");
        axi_read(12'h140, readback);
        if (readback !== 32'h0000_0103)
            $fatal(1, "AXI control register readback mismatch");

        send_image("random_seed_20261119");
        send_image("vertical_edge");
        send_image("checkerboard");
        if (TEST_CAMERA != 0)
            send_image("camera_frame");
        done = 1'b1;
    end

    initial begin
        #50000000;
        $fatal(1, "B3 AXI-wrapper simulation timeout");
    end
endmodule

module tb_conv_axi;
    logic done_32;
    logic done_160;
    logic done_camera;

    tb_conv_axi_case #(.WIDTH(32), .HEIGHT(32), .VECTOR_ROOT("vectors")) case_32 (
        .done(done_32)
    );
    tb_conv_axi_case #(
        .WIDTH(160), .HEIGHT(120), .VECTOR_ROOT("sim/vectors_160x120/vectors")
    ) case_160 (
        .done(done_160)
    );
    tb_conv_axi_case #(
        .WIDTH(160), .HEIGHT(120), .VECTOR_ROOT("camera/vectors"), .TEST_CAMERA(1)
    ) camera_case (
        .done(done_camera)
    );

    initial begin
        wait (done_32 && done_160 && done_camera);
        $display("ALL B3 AXI WRAPPER/GOLDEN COMPARISONS PASSED (32x32, 160x120, camera snapshot)");
        $finish;
    end
endmodule
