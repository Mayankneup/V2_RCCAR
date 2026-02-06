module sonic_sv (
    input  logic        clk,        // 50 MHz
    input  logic        reset_n,    // active-low reset
    output logic        trig,       // to HC-SR04 TRIG
    input  logic        echo,       // from HC-SR04 ECHO (level shifted to 3.3 V)
    output logic [31:0] distance    // distance in cm
);
    // Timing constants (50 MHz)
    localparam int trig_tick = 2_000_000; 		 // 40 ms  (50e6 * 0.04)
    localparam int trig_high_tick   = 500;       // 10 µs  (50e6 * 10e-6)
    localparam int us_tick          = 50;        // 1 µs   (50e6 * 1e-6)

    // ---------------------------
    // Registers
    // ---------------------------
    logic [20:0] period_cnt;   // counts up to 2,000,000
    logic [9:0]  trig_cnt;     // counts up to 500
    logic [5:0]  us_tick_cnt;  // counts up to 50

    logic        trig_r;
    logic [31:0] us_counter;   // echo high time in µs
    logic        echo_d;       // delayed echo for edge detect

    // Output assign
    assign trig     = trig_r;

    // Main process
    always_ff @(posedge clk or negedge reset_n) begin
        if (!reset_n) begin
            period_cnt  <= 21'd0;
            trig_cnt    <= 10'd0;
            us_tick_cnt <= 6'd0;
            trig_r      <= 1'b0;
            us_counter  <= 32'd0;
            distance    <= 32'd0;
            echo_d      <= 1'b0;
        end else begin
            echo_d <= echo;

				// 40 ms period generator for TRIG pulse            
				if (period_cnt >= trig_tick - 1) begin
                period_cnt <= 21'd0;
                // Start a new TRIG pulse
                trig_r   <= 1'b1;
                trig_cnt <= 10'd1;
                
            end else begin
                period_cnt <= period_cnt + 21'd1;
            end

            // 10 µs TRIG pulse width control
            if (trig_r) begin
                if (trig_cnt >= trig_high_tick) begin
                    trig_r   <= 1'b0;      // finish pulse
                    trig_cnt <= 10'd0;
                end else begin
                    trig_cnt <= trig_cnt + 10'd1;
                end
            end

            // 1 µs tick generator and ECHO measurement
            if (us_tick_cnt >= us_tick - 1) begin
                us_tick_cnt <= 6'd0;
                // Every 1 µs do echo measurement
                if (echo) begin
                    us_counter <= us_counter + 32'd1;
                end else begin
                    // ECHO low
                    if (us_counter != 32'd0) begin
                        distance   <= us_counter / 32'd58;
                        us_counter <= 32'd0;
                    end
                end

            end else begin
                us_tick_cnt <= us_tick_cnt + 6'd1;
            end
        end
    end

endmodule
