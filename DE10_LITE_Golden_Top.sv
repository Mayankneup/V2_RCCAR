`define ENABLE_ADC_CLOCK
`define ENABLE_CLOCK1
`define ENABLE_CLOCK2
`define ENABLE_SDRAM
`define ENABLE_HEX0
`define ENABLE_HEX1
`define ENABLE_HEX2
`define ENABLE_HEX3
`define ENABLE_HEX4
`define ENABLE_HEX5
`define ENABLE_KEY
`define ENABLE_LED
`define ENABLE_SW
`define ENABLE_VGA
`define ENABLE_ACCELEROMETER
`define ENABLE_ARDUINO
`define ENABLE_GPIO

module DE10_LITE_Golden_Top(

`ifdef ENABLE_ADC_CLOCK
    input                     ADC_CLK_10,
`endif
`ifdef ENABLE_CLOCK1
    input                     MAX10_CLK1_50,
`endif
`ifdef ENABLE_CLOCK2
    input                     MAX10_CLK2_50,
`endif

`ifdef ENABLE_SDRAM
    output        [12:0]      DRAM_ADDR,
    output         [1:0]      DRAM_BA,
    output                    DRAM_CAS_N,
    output                    DRAM_CKE,
    output                    DRAM_CLK,
    output                    DRAM_CS_N,
    inout         [15:0]      DRAM_DQ,
    output                    DRAM_LDQM,
    output                    DRAM_RAS_N,
    output                    DRAM_UDQM,
    output                    DRAM_WE_N,
`endif

`ifdef ENABLE_HEX0
    output          [7:0]     HEX0,
`endif
`ifdef ENABLE_HEX1
    output          [7:0]     HEX1,
`endif
`ifdef ENABLE_HEX2
    output          [7:0]     HEX2,
`endif
`ifdef ENABLE_HEX3
    output          [7:0]     HEX3,
`endif
`ifdef ENABLE_HEX4
    output          [7:0]     HEX4,
`endif
`ifdef ENABLE_HEX5
    output          [7:0]     HEX5,
`endif

`ifdef ENABLE_KEY
    input           [1:0]     KEY,
`endif

`ifdef ENABLE_LED
    output          [9:0]     LEDR,
`endif

`ifdef ENABLE_SW
    input           [9:0]     SW,
`endif

`ifdef ENABLE_VGA
    output          [3:0]     VGA_B,
    output          [3:0]     VGA_G,
    output                    VGA_HS,
    output          [3:0]     VGA_R,
    output                    VGA_VS,
`endif

`ifdef ENABLE_ACCELEROMETER
    output                    GSENSOR_CS_N,
    input           [2:1]     GSENSOR_INT,
    output                    GSENSOR_SCLK,
    inout                     GSENSOR_SDI,   // MOSI
    inout                     GSENSOR_SDO,   // MISO
`endif

`ifdef ENABLE_ARDUINO
    inout         [15:0]      ARDUINO_IO,
    inout                     ARDUINO_RESET_N,
`endif

`ifdef ENABLE_GPIO
    inout         [35:0]      GPIO
`endif
);

// Clock / reset
wire clk     = MAX10_CLK1_50;
wire reset_n = KEY[0];   // active-low reset


// G-SENSOR 
logic        data_valid;
logic [15:0] data_x, data_y, data_z;

logic spi_sdi_core;
logic spi_sclk_core;
logic spi_csn_core;
logic spi_sdo_core;

// G-SENSOR INSTANCE
assign GSENSOR_SDI   = spi_sdi_core;
assign spi_sdo_core  = GSENSOR_SDO;
assign GSENSOR_SDO   = 1'bz;
assign GSENSOR_SCLK  = spi_sclk_core;
assign GSENSOR_CS_N  = spi_csn_core;

gsensor #(
    .CLK_FREQUENCY    (50_000_000),
    .SPI_FREQUENCY    (2_000_000),
    .IDLE_NS          (200),
    .UPDATE_FREQUENCY (50)
) u_gsensor (
    .reset_n    (reset_n),
    .clk        (clk),
    .data_valid (data_valid),
    .data_x     (data_x),
    .data_y     (data_y),
    .data_z     (data_z),

    .SPI_SDI    (spi_sdi_core),
    .SPI_SDO    (spi_sdo_core),
    .SPI_CSN    (spi_csn_core),
    .SPI_CLK    (spi_sclk_core)
);

// 7-SEG 
function automatic [6:0] seg_digit(input [3:0] n);
    begin
        case(n)
            4'd0: seg_digit = 7'b1000000;
            4'd1: seg_digit = 7'b1111001;
            4'd2: seg_digit = 7'b0100100;
            4'd3: seg_digit = 7'b0110000;
            4'd4: seg_digit = 7'b0011001;
            4'd5: seg_digit = 7'b0010010;
            4'd6: seg_digit = 7'b0000010;
            4'd7: seg_digit = 7'b1111000;
            4'd8: seg_digit = 7'b0000000;
            4'd9: seg_digit = 7'b0010000;
            default: seg_digit = 7'b1111111; // blank
        endcase
    end
endfunction

function automatic [6:0] seg_minus();
    begin
        seg_minus = 7'b0111111;      // center segment only
    end
endfunction

function automatic [6:0] seg_blank();
    begin
        seg_blank = 7'b1111111;      // all off
    end
endfunction

// sign-extend ADXL345 10-bit to 16-bit
function automatic signed [15:0] se10(input [15:0] raw);
    reg [9:0] v;
    begin
        v    = raw[9:0];
        se10 = {{6{v[9]}}, v};
    end
endfunction

// HEX registers
`ifdef ENABLE_HEX0 logic [7:0] HEX0_r; assign HEX0 = HEX0_r; `endif
`ifdef ENABLE_HEX1 logic [7:0] HEX1_r; assign HEX1 = HEX1_r; `endif
`ifdef ENABLE_HEX2 logic [7:0] HEX2_r; assign HEX2 = HEX2_r; `endif
`ifdef ENABLE_HEX3 logic [7:0] HEX3_r; assign HEX3 = HEX3_r; `endif
`ifdef ENABLE_HEX4 logic [7:0] HEX4_r; assign HEX4 = HEX4_r; `endif
`ifdef ENABLE_HEX5 logic [7:0] HEX5_r; assign HEX5 = HEX5_r; `endif

logic [7:0] HEX0_next, HEX1_next, HEX2_next;
logic [7:0] HEX3_next, HEX4_next, HEX5_next;

// X from -99 to 99
logic signed [15:0] x16, xcg;
int                 tx;
int                 ax_i;
logic [3:0]         x_tens, x_ones;

// Y from -99 to 99
logic signed [15:0] y16, ycg;
int                 ty;
int                 ay_i;
logic [3:0]         y_tens, y_ones;

// SONIC SENSOR
logic [31:0] dist_cm;

sonic_sv u_sonic (
    .clk      (MAX10_CLK1_50),
    .reset_n  (reset_n),
    .trig     (GPIO[0]),   // TRIG				//GPIO
    .echo     (GPIO[2]),   // ECHO				//GPIO
    .distance (dist_cm)
);

always_comb begin
    HEX0_next = {1'b1, seg_digit(4'd0)};
    HEX1_next = {1'b1, seg_digit(4'd0)};
    HEX2_next = {1'b1, seg_blank()};
    HEX3_next = {1'b1, seg_digit(4'd0)};
    HEX4_next = {1'b1, seg_digit(4'd0)};
    HEX5_next = {1'b1, seg_digit(4'd0)};

    // X from accelerometer
    x16 = se10(data_x);
    tx  = x16 * 100;

    if (tx >= 0) tx = (tx + 128) >>> 8;
    else         tx = (tx - 128) >>> 8;

    if (tx >  99) xcg =  99;
    else if (tx < -99) xcg = -99;
    else               xcg = tx[15:0];

    ax_i   = (xcg < 0) ? -xcg : xcg;
    x_tens = (ax_i / 10) % 10;
    x_ones =  ax_i       % 10;

    HEX0_next = {1'b1, seg_digit(x_ones)};
    HEX1_next = {1'b1, seg_digit(x_tens)};
    HEX2_next = {1'b1, (xcg < 0) ? seg_minus() : seg_blank()};

    // Y from accelerometer
    y16 = se10(data_y);
    ty  = y16 * 100;

    if (ty >= 0) ty = (ty + 128) >>> 8;
    else         ty = (ty - 128) >>> 8;

    if (ty >  99) ycg =  99;
    else if (ty < -99) ycg = -99;
    else               ycg = ty[15:0];

    ay_i   = (ycg < 0) ? -ycg : ycg;
    y_tens = (ay_i / 10) % 10;
    y_ones =  ay_i       % 10;

    HEX3_next = {1'b1, seg_digit(y_ones)};
    HEX4_next = {1'b1, seg_digit(y_tens)};
    HEX5_next = {1'b1, (ycg < 0) ? seg_minus() : seg_blank()};
end

always_ff @(posedge clk or negedge reset_n) begin
    if (!reset_n) begin
    `ifdef ENABLE_HEX0 HEX0_r <= {1'b1, seg_digit(4'd0)}; `endif
    `ifdef ENABLE_HEX1 HEX1_r <= {1'b1, seg_digit(4'd0)}; `endif
    `ifdef ENABLE_HEX2 HEX2_r <= {1'b1, seg_blank()};     `endif
    `ifdef ENABLE_HEX3 HEX3_r <= {1'b1, seg_digit(4'd0)}; `endif
    `ifdef ENABLE_HEX4 HEX4_r <= {1'b1, seg_digit(4'd0)}; `endif
    `ifdef ENABLE_HEX5 HEX5_r <= {1'b1, seg_digit(4'd0)}; `endif
    end
    else if (data_valid) begin
    `ifdef ENABLE_HEX0 HEX0_r <= HEX0_next; `endif
    `ifdef ENABLE_HEX1 HEX1_r <= HEX1_next; `endif
    `ifdef ENABLE_HEX2 HEX2_r <= HEX2_next; `endif
    `ifdef ENABLE_HEX3 HEX3_r <= HEX3_next; `endif
    `ifdef ENABLE_HEX4 HEX4_r <= HEX4_next; `endif
    `ifdef ENABLE_HEX5 HEX5_r <= HEX5_next; `endif
    end
end

// CLOCK DIVIDERS
logic clk_2k;

ClockDivider2K u_div2k (
    .cin  (MAX10_CLK1_50),
    .cout (clk_2k)
);

logic        motor_ok;        // path clear (for LED/debug)
logic        obstacle;        // Distance <= 5cm 
logic signed [15:0] x_val;
logic [7:0]  duty_cycle;

// obstacle if distance < 5 cm
assign obstacle = (dist_cm < 32'd5);

assign motor_ok = ~obstacle;
logic signed [15:0] abs_x;     

// X tilt with 2 duty ranges

/*
Duty Cycle Selection

For an 8-bit PWM signal, the duty cycle register ranges from 0 to 255.

To select the desired duty cycle, substitute the required percentage (x) into
the formula below and compute the value:

Duty Cycle Value = floor((x * 255) / 100)

Where:
    x = desired duty cycle percentage (0–100)
*/

localparam logic [7:0] DUTY_SLOW = 8'd90;   // ~35%				/
localparam logic [7:0] DUTY_FAST = 8'd180;  // ~70%

always_comb begin
    x_val = xcg;   // -99..+99

    abs_x = (x_val < 0) ? -x_val : x_val;

    if (abs_x > 16)
        duty_cycle = DUTY_FAST;  // |tilt| > 16
    else
        duty_cycle = DUTY_SLOW;  // -16..16
end


// DIRECTION CONTROL (WASD from GPIO -> DE10 Lite)
logic F_cmd, B_cmd, L_cmd, R_cmd;

assign F_cmd = GPIO[32];  // W				//GPIO
assign L_cmd = GPIO[33];  // A				//GPIO
assign B_cmd = GPIO[34];  // S				//GPIO
assign R_cmd = GPIO[35];  // D				//GPIO

logic F_cmd_g, B_cmd_g, L_cmd_g, R_cmd_g;

// Backward always allowed
assign B_cmd_g = B_cmd;
// Forward / Left / Right disabled when obstacle too close
assign F_cmd_g = obstacle ? 1'b0 : F_cmd;
assign L_cmd_g = obstacle ? 1'b0 : L_cmd;
assign R_cmd_g = obstacle ? 1'b0 : R_cmd;

// "any command" AFTER gating
wire any_cmd = F_cmd_g | B_cmd_g | L_cmd_g | R_cmd_g;

// Show GATED cmds on LEDs for confirmation
assign LEDR[9] = F_cmd_g;
assign LEDR[8] = B_cmd_g;
assign LEDR[7] = L_cmd_g;
assign LEDR[6] = R_cmd_g;

assign LEDR[0] = motor_ok;      // 1 = clear
assign LEDR[1] = obstacle;      // 1 = too close

assign LEDR[5:2] = 4'b0000;

// PWM FOR BOTH L298Ns (ENABLE PINS)
// Enabled only when any_cmd is active
MotorPWM_EN u_pwm_front (
    .cin          (MAX10_CLK1_50),
    .enable       (any_cmd),
    .duty_cycle   (duty_cycle),
    .enable_pwm_A (GPIO[1]),   // front ENA				//GPIO
    .enable_pwm_B (GPIO[3])    // front ENB				//GPIO
);

MotorPWM_EN u_pwm_rear (
    .cin          (MAX10_CLK1_50),
    .enable       (any_cmd),
    .duty_cycle   (duty_cycle),
    .enable_pwm_A (GPIO[5]),   // rear ENA				//GPIO
    .enable_pwm_B (GPIO[7])    // rear ENB				//GPIO
);


// Raw outputs from state machine
logic IN1_f_cmd, IN2_f_cmd, IN3_f_cmd, IN4_f_cmd;
logic IN1_r_cmd, IN2_r_cmd, IN3_r_cmd, IN4_r_cmd;

// Gated outputs (after any_cmd)
logic IN1_f, IN2_f, IN3_f, IN4_f;
logic IN1_r, IN2_r, IN3_r, IN4_r;

// Map GPIO to gated outputs
assign GPIO[9] = IN1_f;					//GPIO
assign GPIO[15] = IN2_f;				//GPIO
assign GPIO[11] = IN3_f;				//GPIO
assign GPIO[13] = IN4_f;				//GPIO

assign GPIO[25] = IN1_r;				//GPIO
assign GPIO[27] = IN2_r;				//GPIO
assign GPIO[29] = IN3_r;				//GPIO
assign GPIO[31] = IN4_r;				//GPIO

// Gate directions with any_cmd (not motor_ok)
assign IN1_f = any_cmd ? IN1_f_cmd : 1'b0;
assign IN2_f = any_cmd ? IN2_f_cmd : 1'b0;
assign IN3_f = any_cmd ? IN3_f_cmd : 1'b0;
assign IN4_f = any_cmd ? IN4_f_cmd : 1'b0;

assign IN1_r = any_cmd ? IN1_r_cmd : 1'b0;
assign IN2_r = any_cmd ? IN2_r_cmd : 1'b0;
assign IN3_r = any_cmd ? IN3_r_cmd : 1'b0;
assign IN4_r = any_cmd ? IN4_r_cmd : 1'b0;

motor_control control (
    .clk     (MAX10_CLK1_50),
    .reset_n (reset_n),
    .F       (F_cmd_g),
    .B       (B_cmd_g),
    .L       (L_cmd_g),
    .R       (R_cmd_g),
    .F1      (IN1_f_cmd),
    .F2      (IN2_f_cmd),
    .F3      (IN3_f_cmd),
    .F4      (IN4_f_cmd),
    .R1      (IN1_r_cmd),
    .R2      (IN2_r_cmd),
    .R3      (IN3_r_cmd),
    .R4      (IN4_r_cmd)
);



endmodule
