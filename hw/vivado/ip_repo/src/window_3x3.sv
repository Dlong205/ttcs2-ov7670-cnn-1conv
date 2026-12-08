// Horizontal shift registers over the current and two delayed image rows.
// Pixel byte 0 is the top-left sample; byte 8 is the current bottom-right.
module window_3x3 #(
    parameter integer WIDTH = 32,
    parameter integer X_W = (WIDTH < 2) ? 1 : $clog2(WIDTH)
) (
    input  logic           clk,
    input  logic           rst,
    input  logic           ce,
    input  logic [X_W-1:0] x,
    input  logic [7:0]     pixel,
    input  logic [7:0]     row_1,
    input  logic [7:0]     row_2,
    output logic [71:0]    pixels
);
    logic [7:0] top_d1, top_d2;
    logic [7:0] mid_d1, mid_d2;
    logic [7:0] bot_d1, bot_d2;

    always_comb begin
        pixels[ 0*8 +: 8] = top_d2;
        pixels[ 1*8 +: 8] = top_d1;
        pixels[ 2*8 +: 8] = row_2;
        pixels[ 3*8 +: 8] = mid_d2;
        pixels[ 4*8 +: 8] = mid_d1;
        pixels[ 5*8 +: 8] = row_1;
        pixels[ 6*8 +: 8] = bot_d2;
        pixels[ 7*8 +: 8] = bot_d1;
        pixels[ 8*8 +: 8] = pixel;
    end

    always_ff @(posedge clk) begin
        if (rst) begin
            top_d1 <= '0;
            top_d2 <= '0;
            mid_d1 <= '0;
            mid_d2 <= '0;
            bot_d1 <= '0;
            bot_d2 <= '0;
        end else if (ce) begin
            if (x == '0) begin
                top_d2 <= '0;
                mid_d2 <= '0;
                bot_d2 <= '0;
            end else begin
                top_d2 <= top_d1;
                mid_d2 <= mid_d1;
                bot_d2 <= bot_d1;
            end
            top_d1 <= row_2;
            mid_d1 <= row_1;
            bot_d1 <= pixel;
        end
    end
endmodule
