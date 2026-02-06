//  Clock Divider 2 kHz
module ClockDivider2K(
    input  logic cin,
    output logic cout
);
    logic [14:0] counter = 15'd0;
    localparam logic [14:0] DIVISOR = 15'd25_000; 

    always_ff @(posedge cin) begin
        counter <= counter + 15'd1;
        if (counter >= (DIVISOR - 1))
            counter <= 15'd0;
    end

    assign cout = (counter < DIVISOR/2) ? 1'b1 : 1'b0;
endmodule
