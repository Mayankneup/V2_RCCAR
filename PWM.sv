module MotorPWM_EN (
    input  logic       cin,         // use 50 MHz clock
    input  logic       enable,      // 1 = PWM active
    input  logic [7:0] duty_cycle,  // 0..255

    output logic       enable_pwm_A, 
    output logic       enable_pwm_B  
);
    logic [7:0] count;

    always_ff @(posedge cin) begin
        count <= count + 8'd1;
    end

    logic pwm_high;
    always_comb begin
        pwm_high = (count < duty_cycle);
    end

    assign enable_pwm_A = enable && pwm_high;
    assign enable_pwm_B = enable && pwm_high;

endmodule



module motor_control (
    input  logic clk,
    input  logic reset_n,  
    input  logic F, B, L, R,
    output logic F1, F2, F3, F4,
    output logic R1, R2, R3, R4
);

    // State definition
    typedef enum logic [2:0] {
        STOP     = 3'b000,
        FORWARD  = 3'b001,
        BACKWARD = 3'b010,
        LEFT     = 3'b011,
        RIGHT    = 3'b100
    } state_t;

    state_t current, next;

    // State transitions (sequential)
    always_ff @(posedge clk or negedge reset_n) begin
        if (!reset_n)
            current <= STOP;
        else
            current <= next;
    end

    // Next state logic (combinational)
    always_comb begin
        unique case ({F, B, L, R})
            4'b1000: next = FORWARD;
            4'b0100: next = BACKWARD;
            4'b0010: next = LEFT;
            4'b0001: next = RIGHT;
            default: next = STOP;
        endcase
    end

    // Output logic based on current state
    always_ff @(posedge clk or negedge reset_n) begin
        if (!reset_n) begin
            F1 <= 1'b0; F2 <= 1'b0; F3 <= 1'b0; F4 <= 1'b0;
            R1 <= 1'b0; R2 <= 1'b0; R3 <= 1'b0; R4 <= 1'b0;
        end else begin
            unique case (current)
                FORWARD: begin
                    F1 <= 1'b1; F2 <= 1'b0; F3 <= 1'b0; F4 <= 1'b1;
                    R1 <= 1'b1; R2 <= 1'b0; R3 <= 1'b0; R4 <= 1'b1;
                end
                BACKWARD: begin
                    F1 <= 1'b0; F2 <= 1'b1; F3 <= 1'b1; F4 <= 1'b0;
                    R1 <= 1'b0; R2 <= 1'b1; R3 <= 1'b1; R4 <= 1'b0;
                end
                LEFT: begin
                    F1 <= 1'b0; F2 <= 1'b0; F3 <= 1'b0; F4 <= 1'b1;
                    R1 <= 1'b0; R2 <= 1'b0; R3 <= 1'b0; R4 <= 1'b1;
                end
                RIGHT: begin
                    F1 <= 1'b1; F2 <= 1'b0; F3 <= 1'b0; F4 <= 1'b0;
                    R1 <= 1'b1; R2 <= 1'b0; R3 <= 1'b0; R4 <= 1'b0;
                end
                default: begin // STOP and anything else
                    F1 <= 1'b0; F2 <= 1'b0; F3 <= 1'b0; F4 <= 1'b0;
                    R1 <= 1'b0; R2 <= 1'b0; R3 <= 1'b0; R4 <= 1'b0;
                end
            endcase
        end
    end

endmodule




