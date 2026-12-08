// Active-low push-button debounce with a one-clock pulse per press.
// ~20 ms stable time at 50 MHz.
module button_debounce (
    input  logic clk,
    input  logic rst_n,
    input  logic raw,
    output logic pulse
);
    logic [1:0]  sync;
    logic [19:0] cnt;
    logic        stable, prev;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            sync   <= 2'b11;
            cnt    <= '0;
            stable <= 1'b1;
            prev   <= 1'b1;
            pulse  <= 1'b0;
        end else begin
            sync  <= {sync[0], raw};
            pulse <= 1'b0;
            if (sync[1] != stable) begin
                stable <= sync[1];
                cnt    <= '0;
            end else if (cnt != 20'hFFFFF) begin
                cnt <= cnt + 1'b1;
            end else if (stable != prev) begin
                prev <= stable;
                if (!stable) pulse <= 1'b1;  // press only, active-low
            end
        end
    end
endmodule
