`ifndef OV7670_INIT_FILE
`define OV7670_INIT_FILE "rtl/ov7670_vga_yuv422.mem"
`endif

module ov7670_init_top #(
  parameter int NUM_REGS = 157,
  parameter logic [7:0] DVP_SP_VALUE = 8'h82,
  parameter bit COLOR_BAR_ENABLE = 1'b0,
  parameter logic [7:0] SCCB_WRITE_ADDR = 8'h42
) (
  input  logic       clk,
  input  logic       rst_n,
  inout  wire        cam_scl,
  inout  wire        cam_sda,
  output wire        cam_reset_n,
  output wire        cam_pwdn,
  input  logic       cam_pclk,
  input  logic       cam_vsync,
  input  logic       cam_href,
`ifdef OV7670_EXPORT_DONE
  output wire        init_done,
`endif
  output wire [3:0]  led,
  output reg  [15:0] sccb_ack_count
);
  logic [15:0] cfg [0:NUM_REGS-1];
  initial $readmemh(`OV7670_INIT_FILE, cfg);

  logic scl_low = 1'b0;
  logic sda_low = 1'b0;
  assign cam_scl = scl_low ? 1'b0 : 1'bz;
  assign cam_sda = sda_low ? 1'b0 : 1'bz;
  assign cam_pwdn = 1'b0;

  logic [18:0] startup = '0;
  assign cam_reset_n = (startup >= 19'd250000);
  wire ready = (startup >= 19'd500000);
  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) startup <= '0;
    else if (!ready) startup <= startup + 1'b1;
  end

  logic [7:0] divider = '0;
  wire tick = (divider == 8'd249);
  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) divider <= '0;
    else if (tick) divider <= '0;
    else divider <= divider + 1'b1;
  end

  typedef enum logic [3:0] {
    NEXT_OP,
    START_IDLE, START_DATA_LOW, START_CLOCK_LOW,
    TX_SETUP, TX_HIGH, TX_FALL,
    ACK_SETUP, ACK_HIGH, ACK_END,
    STOP_LOW, STOP_CLOCK_HIGH, STOP_DONE,
    DONE
  } state_t;
  state_t state = NEXT_OP;
  logic [7:0] reg_index = '0;
  logic [2:0] word_index = '0;
  logic [7:0] tx_byte = '0;
  logic [2:0] bit_index = '0;
  logic       pass = 1'b0;

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      state <= NEXT_OP;
      reg_index <= '0;
      word_index <= '0;
      tx_byte <= '0;
      bit_index <= '0;
      pass <= 1'b0;
      scl_low <= 1'b0;
      sda_low <= 1'b0;
      sccb_ack_count <= 16'd0;
    end else if (ready && tick) begin
      case (state)
        NEXT_OP: begin
          if (reg_index == NUM_REGS) begin
            // Ghi moi thanh ghi 2 lan de chong loi SCCB (sai bank thi hau het
            // bang init roi vao thanh ghi sai -> khong xuat DVP du van ACK)
            if (!pass) begin
              pass <= 1'b1;
              reg_index <= '0;
              word_index <= '0;
            end else begin
              state <= DONE;
            end
          end else case (word_index)
            3'd0: state <= START_IDLE;
            3'd1, 3'd2, 3'd3: begin
              case (word_index)
                3'd1: tx_byte <= SCCB_WRITE_ADDR;
                3'd2: tx_byte <= cfg[reg_index][15:8];
                default: begin
                  if (cfg[reg_index] == 16'hd382)
                    tx_byte <= DVP_SP_VALUE;
                  else if (cfg[reg_index] == 16'h1220 && COLOR_BAR_ENABLE)
                    tx_byte <= 8'h22;
                  else
                    tx_byte <= cfg[reg_index][7:0];
                end
              endcase
              bit_index <= 3'd7;
              state <= TX_SETUP;
            end
            default: state <= STOP_LOW;
          endcase
        end
        START_IDLE: begin
          scl_low <= 1'b0;
          sda_low <= 1'b0;
          state <= START_DATA_LOW;
        end
        START_DATA_LOW: begin
          sda_low <= 1'b1;
          state <= START_CLOCK_LOW;
        end
        START_CLOCK_LOW: begin
          scl_low <= 1'b1;
          word_index <= 3'd1;
          state <= NEXT_OP;
        end
        TX_SETUP: begin
          scl_low <= 1'b1;
          sda_low <= !tx_byte[bit_index];
          state <= TX_HIGH;
        end
        TX_HIGH: begin
          scl_low <= 1'b0;
          state <= TX_FALL;
        end
        TX_FALL: begin
          scl_low <= 1'b1;
          if (bit_index == 3'd0) state <= ACK_SETUP;
          else begin
            bit_index <= bit_index - 1'b1;
            state <= TX_SETUP;
          end
        end
        ACK_SETUP: begin
          sda_low <= 1'b0;
          state <= ACK_HIGH;
        end
        ACK_HIGH: begin
          scl_low <= 1'b0;
          state <= ACK_END;
        end
        ACK_END: begin
          scl_low <= 1'b1;
          if (!cam_sda && !sccb_ack_count[15]) sccb_ack_count <= sccb_ack_count + 16'd1;
          word_index <= word_index + 1'b1;
          state <= NEXT_OP;
        end
        STOP_LOW: begin
          scl_low <= 1'b1;
          sda_low <= 1'b1;
          state <= STOP_CLOCK_HIGH;
        end
        STOP_CLOCK_HIGH: begin
          scl_low <= 1'b0;
          state <= STOP_DONE;
        end
        STOP_DONE: begin
          sda_low <= 1'b0;
          reg_index <= reg_index + 1'b1;
          word_index <= '0;
          state <= NEXT_OP;
        end
        DONE: begin
          scl_low <= 1'b0;
          sda_low <= 1'b0;
        end
        default: state <= NEXT_OP;
      endcase
    end
  end

  logic [25:0] heartbeat = '0;
  logic [21:0] monitor_wait = '0;
  wire monitor = (monitor_wait >= 22'd2500000);
  logic [2:0] pclk_sync = '0;
  logic [2:0] vsync_sync = '0;
  logic [2:0] href_sync = '0;
  logic pclk_seen = 1'b0;
  logic vsync_seen = 1'b0;
  logic href_seen = 1'b0;
  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      heartbeat <= '0;
      monitor_wait <= '0;
      pclk_sync <= '0;
      vsync_sync <= '0;
      href_sync <= '0;
      pclk_seen <= 1'b0;
      vsync_seen <= 1'b0;
      href_seen <= 1'b0;
    end else begin
      heartbeat <= heartbeat + 1'b1;
      if ((state == DONE) && !monitor) monitor_wait <= monitor_wait + 1'b1;
      pclk_sync <= {pclk_sync[1:0], cam_pclk};
      vsync_sync <= {vsync_sync[1:0], cam_vsync};
      href_sync <= {href_sync[1:0], cam_href};
      if (monitor) begin
        if (pclk_sync[2] ^ pclk_sync[1]) pclk_seen <= 1'b1;
        if (vsync_sync[2] ^ vsync_sync[1]) vsync_seen <= 1'b1;
        if (href_sync[2] ^ href_sync[1]) href_seen <= 1'b1;
      end
    end
  end
  assign led = {href_seen, vsync_seen, pclk_seen,
                (state == DONE) && heartbeat[25]};
`ifdef OV7670_EXPORT_DONE
  assign init_done = (state == DONE);
`endif
endmodule
