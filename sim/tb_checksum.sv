`timescale 1ns/1ps
module tb_checksum;
    logic clk = 0;
    logic rst_n = 0;
    logic [3:0] led;

    always #10 clk = ~clk;

    ov7670_checksum_top dut (
        .clk(clk),
        .rst_n(rst_n),
        .led(led)
    );

    initial begin
        #200 rst_n = 1;
        wait (led[1] === 1'b1);
        #100;
        $display("CHECKSUM LED=%b (LED2 conv pass, LED3 pool pass)", led);
        if (led[2] && led[3])
            $display("CHECKSUM TEST PASS");
        else
            $display("CHECKSUM TEST FAIL");
        $finish;
    end

    initial begin
        #2000000;
        $display("CHECKSUM TEST TIMEOUT led=%b", led);
        $finish;
    end
endmodule
