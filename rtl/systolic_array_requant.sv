module systolic_array_requant #(
    parameter N = 4,
    parameter DATA_WIDTH = 8,
    parameter ACC_WIDTH = 32
)(
    input logic clk,
    input logic rst,
    input logic clear_acc,
    input logic valid_in,

    input logic signed [DATA_WIDTH-1:0] a_in [0:N-1],
    input logic signed [DATA_WIDTH-1:0] b_in [0:N-1],

    input logic signed [31:0] bias [0:N-1][0:N-1],
    input logic signed [31:0] multiplier,
    input logic signed [7:0] zero_point,
    input logic relu_enable,

    output logic signed [ACC_WIDTH-1:0] c_out [0:N-1][0:N-1],
    output logic signed [7:0] q_out [0:N-1][0:N-1]
);

    systolic_array #(
        .N(N),
        .DATA_WIDTH(DATA_WIDTH),
        .ACC_WIDTH(ACC_WIDTH)
    ) array_inst (
        .clk(clk),
        .rst(rst),
        .clear_acc(clear_acc),
        .valid_in(valid_in),
        .a_in(a_in),
        .b_in(b_in),
        .c_out(c_out)
    );

    generate
        for (genvar r = 0; r < N; r++) begin : REQUANT_ROW
            for (genvar c = 0; c < N; c++) begin : REQUANT_COL

                requant requant_inst (
                    .acc_in(c_out[r][c]),
                    .bias(bias[r][c]),
                    .multiplier(multiplier),
                    .zero_point(zero_point),
                    .relu_enable(relu_enable),
                    .data_out(q_out[r][c])
                );

            end
        end
    endgenerate

endmodule
