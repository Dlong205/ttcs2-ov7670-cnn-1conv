// One signed INT8 3x3 filter. The 40-bit sum lets the top detect values that
// violate the project's signed 32-bit accumulator contract.
module mac_3x3 (
    input  logic [71:0]        pixels,
    input  logic [71:0]        weights,
    input  logic signed [31:0] bias,
    output logic signed [39:0] acc,
    output logic               overflow_32
);
    integer i;
    logic signed [16:0] product;
    logic signed [16:0] weight_ext;
    logic signed [16:0] pixel_ext;
    logic signed [39:0] sum_work;

    always_comb begin
        sum_work = {{8{bias[31]}}, bias};
        product = '0;
        weight_ext = '0;
        pixel_ext = '0;
        for (i = 0; i < 9; i = i + 1) begin
            weight_ext = {{9{weights[i*8+7]}}, weights[i*8 +: 8]};
            pixel_ext = $signed({9'b0, pixels[i*8 +: 8]});
            product = weight_ext * pixel_ext;
            sum_work = sum_work + {{23{product[16]}}, product};
        end
        acc = sum_work;
        overflow_32 = (sum_work[39:32] != {8{sum_work[31]}});
    end
endmodule
