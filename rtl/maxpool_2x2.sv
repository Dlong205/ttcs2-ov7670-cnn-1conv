// 2x2 max-pool for a 32-bit packed stream (4 x uint8 channels).
// Input: conv output WIDTH x HEIGHT, tlast per line.
// Output: (WIDTH/2) x (HEIGHT/2), tlast per line.
module maxpool_2x2 #(
    parameter integer WIDTH  = 318,
    parameter integer HEIGHT = 238,
    parameter integer DATA_W = 32
) (
    input  logic                clk,
    input  logic                rst,
    input  logic [DATA_W-1:0]   s_axis_tdata,
    input  logic                s_axis_tvalid,
    output logic                s_axis_tready,
    input  logic                s_axis_tlast,
    output logic [DATA_W-1:0]   m_axis_tdata,
    output logic                m_axis_tvalid,
    input  logic                m_axis_tready,
    output logic                m_axis_tlast
);

    localparam integer OUT_W = WIDTH / 2;
    localparam integer OUT_H = HEIGHT / 2;

    // One previous line. The current line is kept in cur_prev/current data.
    (* ram_style = "block" *) logic [DATA_W-1:0] linebuf [0:WIDTH-1];

    logic [DATA_W-1:0] cur_prev;
    logic [DATA_W-1:0] out_data;
    logic              out_valid;
    logic              out_last;
    logic [8:0]        x;
    logic [7:0]        y;

    assign s_axis_tready = !out_valid;
    assign m_axis_tvalid = out_valid;
    assign m_axis_tdata  = out_data;
    assign m_axis_tlast  = out_last;

    function automatic logic [7:0] max8(
        input logic [7:0] a, b, c, d
    );
        logic [7:0] m0, m1;
        m0 = (a > b) ? a : b;
        m1 = (c > d) ? c : d;
        max8 = (m0 > m1) ? m0 : m1;
    endfunction

    function automatic logic [31:0] max4x8(
        input logic [31:0] a, b, c, d
    );
        logic [31:0] r;
        r[7:0]   = max8(a[7:0],   b[7:0],   c[7:0],   d[7:0]);
        r[15:8]  = max8(a[15:8],  b[15:8],  c[15:8],  d[15:8]);
        r[23:16] = max8(a[23:16], b[23:16], c[23:16], d[23:16]);
        r[31:24] = max8(a[31:24], b[31:24], c[31:24], d[31:24]);
        max4x8 = r;
    endfunction

    always_ff @(posedge clk) begin
        if (rst) begin
            x <= '0;
            y <= '0;
            cur_prev <= '0;
            out_data <= '0;
            out_valid <= 1'b0;
            out_last <= 1'b0;
        end else begin
            if (out_valid && m_axis_tready)
                out_valid <= 1'b0;

            if (s_axis_tvalid && s_axis_tready) begin
                // Even rows go into the previous-line buffer.
                if (!y[0])
                    linebuf[x] <= s_axis_tdata;

                // Odd rows produce one pooled pixel at each odd x.
                if (y[0] && x[0]) begin
                    out_data  <= max4x8(linebuf[x-1], linebuf[x],
                                        cur_prev, s_axis_tdata);
                    out_valid <= 1'b1;
                    out_last  <= (x == WIDTH-1);
                end

                cur_prev <= s_axis_tdata;
                if (s_axis_tlast) begin
                    x <= '0;
                    if (y == HEIGHT-1) y <= '0;
                    else               y <= y + 1'b1;
                end else begin
                    x <= x + 1'b1;
                end
            end
        end
    end

endmodule
