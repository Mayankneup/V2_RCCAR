/*
[1] M. W. Hildebrand, “gsensor.sv,” GitHub repository. 
Available: https://github.com/hildebrandmw/de10lite-hdl/blob/master/components/gsensor/hdl/gsensor.sv

[2] M. W. Hildebrand, “spi.sv,” GitHub repository. 
Available: https://github.com/hildebrandmw/de10lite-hdl/tree/master/components/spi/hdl

*/


// gsensor + spi 
module gsensor #(
        parameter CLK_FREQUENCY = 50_000_000,
        parameter SPI_FREQUENCY = 2_000_000,
        parameter IDLE_NS = 200,
        parameter UPDATE_FREQUENCY = 50
    )(
        input reset_n,
        input clk,
        output logic data_valid,
        output logic [15:0] data_x,
        output logic [15:0] data_y,
        output logic [15:0] data_z,

        // SPI Signals
        output SPI_SDI,
        input SPI_SDO,
        output SPI_CSN,
        output SPI_CLK
    );

    // Update ticker
    localparam UPDATE_CLOCK_COUNT = CLK_FREQUENCY / UPDATE_FREQUENCY;
    logic [$clog2(UPDATE_CLOCK_COUNT)-1:0] update_clock_counter = 0;
    logic update;

    always_ff @(posedge clk) begin
        if (update_clock_counter == 0) begin
            update_clock_counter <= UPDATE_CLOCK_COUNT - 1'b1;
            update <= 1'b1;
        end else begin
            update_clock_counter <= update_clock_counter - 1'b1;
            update <= 1'b0;
        end
    end

    // Opcodes
    typedef enum logic [2:0] {
        READ, WRITE, WAIT_FOR_IDLE, WAIT_FOR_UPDATE, JUMP, NOTIFY
    } opcode_t;

    // Instruction struct
    typedef struct packed {
        opcode_t opcode;
        logic [7:0] immediate;
    } instruction_t;

    localparam logic WRITE_BIT = 1'b0;
    localparam logic READ_BIT = 1'b1;
    localparam logic SINGLE_ACTION = 1'b0;
    localparam logic MULTI_ACTION = 1'b1;

    // Write Reg Address 
    localparam   BW_RATE         = 6'h2c;
    localparam   POWER_CONTROL   = 6'h2d;
    localparam   DATA_FORMAT     = 6'h31;
    localparam   INT_ENABLE      = 6'h2E;
    localparam   INT_MAP         = 6'h2F;
    localparam   THRESH_ACT      = 6'h24;
    localparam   THRESH_INACT    = 6'h25;
    localparam   TIME_INACT      = 6'h26;
    localparam   ACT_INACT_CTL   = 6'h27;
    localparam   THRESH_FF       = 6'h28;
    localparam   TIME_FF         = 6'h29;

    localparam NUM_INSTRUCTIONS = 44;
    logic [$clog2(NUM_INSTRUCTIONS)-1:0] pc, pc_next;

    instruction_t current_instruction;
    opcode_t current_opcode;

    instruction_t spi_program [0:NUM_INSTRUCTIONS-1];
    initial begin
        spi_program = '{
            // -- Initialization routine
            {WRITE, {WRITE_BIT, SINGLE_ACTION, THRESH_ACT}},  {WRITE, 8'h20}, {WAIT_FOR_IDLE, 8'h00},
            {WRITE, {WRITE_BIT, SINGLE_ACTION, THRESH_INACT}}, {WRITE, 8'h03}, {WAIT_FOR_IDLE, 8'h00},
            {WRITE, {WRITE_BIT, SINGLE_ACTION, TIME_INACT}},   {WRITE, 8'h01}, {WAIT_FOR_IDLE, 8'h00},
            {WRITE, {WRITE_BIT, SINGLE_ACTION, ACT_INACT_CTL}},{WRITE, 8'h7f}, {WAIT_FOR_IDLE, 8'h00},
            {WRITE, {WRITE_BIT, SINGLE_ACTION, THRESH_FF}},    {WRITE, 8'h09}, {WAIT_FOR_IDLE, 8'h00},
            {WRITE, {WRITE_BIT, SINGLE_ACTION, TIME_FF}},      {WRITE, 8'h46}, {WAIT_FOR_IDLE, 8'h00},
            {WRITE, {WRITE_BIT, SINGLE_ACTION, BW_RATE}},      {WRITE, 8'h09}, {WAIT_FOR_IDLE, 8'h00},
            {WRITE, {WRITE_BIT, SINGLE_ACTION, INT_ENABLE}},   {WRITE, 8'h10}, {WAIT_FOR_IDLE, 8'h00},
            {WRITE, {WRITE_BIT, SINGLE_ACTION, INT_MAP}},      {WRITE, 8'h10}, {WAIT_FOR_IDLE, 8'h00},
            {WRITE, {WRITE_BIT, SINGLE_ACTION, DATA_FORMAT}},  {WRITE, 8'h00}, {WAIT_FOR_IDLE, 8'h00},
            {WRITE, {WRITE_BIT, SINGLE_ACTION, POWER_CONTROL}},{WRITE, 8'h08}, {WAIT_FOR_IDLE, 8'h00},

            // -- Main read loop --
            {WAIT_FOR_UPDATE, 8'h00},
            {WRITE, {READ_BIT, MULTI_ACTION, 6'h32}}, // DATAX0..DATAZ1 burst
            {READ, 8'h00}, {READ, 8'h01}, {READ, 8'h02}, {READ, 8'h03}, {READ, 8'h04}, {READ, 8'h05},
            {WAIT_FOR_IDLE, 8'h00},
            {NOTIFY, 8'h00},
            {JUMP, 8'd33}
        };
    end

    // ---------------------- //
    // Instantiate SPI Serdes //
    // ---------------------- //
    logic [7:0] tx_data, rx_data;    
    logic tx_request, rx_request, rx_valid, ack_request, active;

    assign tx_data = current_instruction.immediate;

    spi #(
        .CLK_FREQUENCY(CLK_FREQUENCY),
        .SPI_FREQUENCY(SPI_FREQUENCY),
        .IDLE_NS(IDLE_NS)
    ) u0 (
        .reset_n    (reset_n),
        .clk        (clk),
        .tx_request (tx_request),
        .tx_data    (tx_data),
        .rx_request (rx_request),
        .rx_data    (rx_data),
        .rx_valid   (rx_valid),
        .ack_request(ack_request),
        .active     (active),
        .spi_sdi    (SPI_SDI),
        .spi_sdo    (SPI_SDO),
        .spi_csn    (SPI_CSN),
        .spi_clk    (SPI_CLK)
    );

    // --------- //
    // Processor //
    // --------- //
    logic monitor_rx;
    logic monitor_rx_r;
    logic [7:0] address;
    logic [7:0] memory [5:0];

    always_ff @(posedge clk) begin
        if (monitor_rx) begin
            address <= current_instruction.immediate;
            monitor_rx_r <= 1'b1;
        end else if (rx_valid) begin
            monitor_rx_r <= 1'b0;
        end

        if (rx_valid && monitor_rx_r) begin
            memory[address] <= rx_data;
        end
    end

    assign data_x = {memory[1], memory[0]};
    assign data_y = {memory[3], memory[2]};
    assign data_z = {memory[5], memory[4]};

    always_ff @(posedge clk) begin  
        pc <= pc_next;
        current_instruction <= spi_program[pc_next];
    end

    always_comb begin
        if (reset_n == 1'b0) pc_next = 0;
        else                 pc_next = pc;

        tx_request = 1'b0; 
        rx_request = 1'b0;
        data_valid = 1'b0;
        monitor_rx = 1'b0;

        current_opcode = current_instruction.opcode;

        case (current_opcode)
            READ: begin
                rx_request = 1'b1;
                if (ack_request) begin
                    monitor_rx = 1'b1;
                    pc_next = pc + 1'b1;
                end
            end
            WRITE: begin
                tx_request = 1'b1;
                if (ack_request) pc_next = pc + 1'b1;
            end
            WAIT_FOR_IDLE:   if (!active) pc_next = pc + 1'b1;
            WAIT_FOR_UPDATE: if (update)  pc_next = pc + 1'b1;
            JUMP:            pc_next = current_instruction.immediate;
            NOTIFY: begin
                data_valid = 1'b1;
                pc_next = pc + 1'b1;
            end
        endcase
    end
endmodule

module spi #(
        parameter DATASIZE = 8,
        parameter CLK_FREQUENCY = 50_000_000,
        parameter SPI_FREQUENCY = 2_000_000,
        parameter IDLE_NS = 200
    ) (
        input   reset_n,
        input   clk,
        input                       tx_request,
        input   [DATASIZE-1:0]      tx_data,
        input                       rx_request,
        output logic [DATASIZE-1:0] rx_data,
        output logic                rx_valid,
        output logic                ack_request,
        output logic                active,
        output logic spi_sdi,
        input        spi_sdo,
        output logic spi_csn,
        output logic spi_clk
    );

    localparam longint CLOCK_COUNT = IDLE_NS * CLK_FREQUENCY;
    localparam IDLE_CLOCKS =  CLOCK_COUNT / 1_000_000_000; 
    logic [$clog2(IDLE_CLOCKS)-1:0] idlecount, idlecount_next;

    localparam CLK_COUNT = CLK_FREQUENCY / (2 * SPI_FREQUENCY);
    logic [$clog2(CLK_COUNT)-1:0] clk_counter;

    logic spi_clk_enable, spi_clk_last, spi_clk_falling, spi_clk_rising;
    always_ff @(posedge clk) begin
        if (spi_clk_enable) begin
            if (clk_counter == 0) begin
                spi_clk <= ~spi_clk;
                clk_counter <= CLK_COUNT - 1'b1;
            end else begin
                clk_counter <= clk_counter - 1'b1;
            end
        end else begin
            spi_clk <= 1'b1;
            clk_counter <= 0;
        end
        spi_clk_last <= spi_clk;
    end
    assign spi_clk_falling = (spi_clk == 1'b0) && (spi_clk_last == 1'b1);
    assign spi_clk_rising  = (spi_clk == 1'b1) && (spi_clk_last == 1'b0);

    logic pending_request; assign pending_request = tx_request | rx_request;

    typedef enum logic [1:0] {IDLE, TO_ACTIVE, ACTIVE, TO_IDLE} state_t;
    state_t state, state_next;

    logic [$clog2(DATASIZE)-1:0] count, count_next;
    logic spi_csn_next, spi_sdi_next, rx_valid_next;

    logic save_requests, tx_request_r, rx_request_r; 
    logic [DATASIZE-1:0] tx_data_r;
    logic [DATASIZE-1:0] rx_data_next;

    always_ff @(posedge clk) begin
        if (reset_n == 1'b0) begin
            state <= IDLE; spi_csn <= 1'b1; spi_sdi <= 1'b1; idlecount <= 0;
        end else begin
            state <= state_next; spi_csn <= spi_csn_next; spi_sdi <= spi_sdi_next; idlecount <= idlecount_next;
        end

        count <= count_next;
        rx_data <= rx_data_next;
        rx_valid <= rx_valid_next;

        if (save_requests) begin
            tx_request_r = tx_request; tx_data_r = tx_data; rx_request_r = rx_request;
        end 
    end

    always_comb begin
        state_next = state; count_next = count;
        spi_sdi_next = spi_sdi; spi_csn_next = 1'b1;
        rx_data_next = rx_data; rx_valid_next = 1'b0;
        idlecount_next = idlecount;

        save_requests = 1'b0; spi_clk_enable = 1'b0; ack_request = 1'b0; active = 1'b1;
        
        case (state)
            IDLE: begin
                active = 1'b0;
                if (pending_request && (idlecount == 0)) begin
                    save_requests = 1'b1; spi_csn_next = 1'b0; state_next = TO_ACTIVE;
                end
                if (idlecount > 0) idlecount_next = idlecount - 1'b1;
            end

            TO_ACTIVE: begin
                spi_csn_next = 1'b0; spi_clk_enable = 1'b1; ack_request = 1'b1;
                count_next = DATASIZE - 1'b1; state_next = ACTIVE; 
            end

            ACTIVE: begin
                spi_csn_next = 1'b0; spi_clk_enable = 1'b1;

                if (tx_request_r && spi_clk_falling) spi_sdi_next = tx_data_r[count];
                if (rx_request_r && spi_clk_rising)  rx_data_next = {rx_data[DATASIZE-2:0], spi_sdo};

                if (spi_clk_rising) begin
                    if (count == 0) begin
                        if (rx_request_r) rx_valid_next = 1'b1;
                        if (pending_request) begin
                            save_requests = 1'b1; state_next = TO_ACTIVE;
                        end else begin
                            state_next = TO_IDLE;
                        end
                    end else begin
                        count_next = count - 1'b1;
                    end
                end 
            end

            TO_IDLE: begin
                spi_csn_next = 1'b0; spi_sdi_next = 1'b1; idlecount_next = IDLE_CLOCKS - 1'b1; state_next = IDLE;
            end
        endcase
    end
endmodule 

