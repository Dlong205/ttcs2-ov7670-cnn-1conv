// Two rolling image rows. Reads are asynchronous so each accepted pixel can
// form a 3x3 window in the same cycle; Vivado may map these arrays to LUT RAM.
module line_buffer #(
    parameter integer WIDTH = 32,
    parameter integer X_W = (WIDTH < 2) ? 1 : $clog2(WIDTH)
) (
    input  logic          clk,
    input  logic          ce,
    input  logic [X_W-1:0] x,
    input  logic [7:0]    pixel,
    output logic [7:0]    row_1,
    output logic [7:0]    row_2
);
    logic [7:0] line_1 [0:WIDTH-1];
    logic [7:0] line_2 [0:WIDTH-1];

    always_comb begin
        row_1 = line_1[x];
        row_2 = line_2[x];
    end

    always_ff @(posedge clk) begin
        if (ce) begin
            line_2[x] <= line_1[x];
            line_1[x] <= pixel;
        end
    end
endmodule
