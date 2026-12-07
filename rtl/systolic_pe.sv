
module systolic_pe #(
    parameter DATA_WIDTH = 8,
    parameter ACC_WIDTH  = 32
)(
    input  logic clk,
    input  logic rst,
    input  logic clear_acc,

    input  logic valid_in,

    input  logic signed [DATA_WIDTH-1:0] a_in,
    input  logic signed [DATA_WIDTH-1:0] b_in,

    output logic signed [DATA_WIDTH-1:0] a_out,
    output logic signed [DATA_WIDTH-1:0] b_out,

    output logic valid_out,

    output logic signed [ACC_WIDTH-1:0] acc
);

    localparam PROD_WIDTH = 2 * DATA_WIDTH;

    logic signed [PROD_WIDTH-1:0] product;
    logic signed [ACC_WIDTH-1:0] product_ext;

    // Signed multiplication
    assign product = a_in * b_in;

    // Sign extension to accumulator width
    assign product_ext =
        {{(ACC_WIDTH-PROD_WIDTH){product[PROD_WIDTH-1]}},
          product};

    // Registered forwarding and local accumulation
    always_ff @(posedge clk) begin

        if (rst) begin
            a_out     <= '0;
            b_out     <= '0;
            valid_out <= 1'b0;
            acc       <= '0;
        end

        else if (clear_acc) begin
            acc       <= '0;
            valid_out <= 1'b0;
        end

        else begin

            // Forward data to neighboring PE
            a_out     <= a_in;
            b_out     <= b_in;
            valid_out <= valid_in;

            // Accumulate only when valid data arrives
            if (valid_in)
                acc <= acc + product_ext;

        end
    end

endmodule

