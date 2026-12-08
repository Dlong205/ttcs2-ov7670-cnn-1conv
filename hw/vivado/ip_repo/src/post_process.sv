// Shared rounding, arithmetic shift, ReLU/absolute value, and uint8 clamp.
module post_process (
    input  logic signed [39:0] acc,
    input  logic [4:0]         shift,
    input  logic               mode_abs,
    output logic [7:0]         result
);
    logic signed [40:0] acc_ext;
    logic signed [40:0] rounded;
    logic signed [40:0] scaled;
    logic signed [40:0] magnitude;
    logic signed [40:0] round_offset;

    always_comb begin
        acc_ext = {acc[39], acc};
        if (shift == 0)
            round_offset = '0;
        else
            round_offset = 41'sd1 <<< (shift - 1'b1);
        rounded = acc_ext + round_offset;
        scaled = rounded >>> shift;
        magnitude = (scaled < 0) ? -scaled : scaled;

        if (mode_abs) begin
            if (magnitude > 41'sd255)
                result = 8'hFF;
            else
                result = magnitude[7:0];
        end else begin
            if (scaled <= 0)
                result = 8'h00;
            else if (scaled > 41'sd255)
                result = 8'hFF;
            else
                result = scaled[7:0];
        end
    end
endmodule
