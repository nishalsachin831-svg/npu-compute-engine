
module systolic_array #(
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

    output logic signed [ACC_WIDTH-1:0] c_out [0:N-1][0:N-1]
);

    logic signed [DATA_WIDTH-1:0] a_grid [0:N-1][0:N];
    logic signed [DATA_WIDTH-1:0] b_grid [0:N][0:N-1];

    logic valid_a [0:N-1][0:N];
    logic valid_b [0:N][0:N-1];

    logic valid_grid [0:N-1][0:N-1];

    // A input skew: row i delayed by i cycles
    generate
        for (genvar i = 0; i < N; i++) begin : A_SKEW

            if (i == 0) begin
                assign a_grid[i][0] = a_in[i];
                assign valid_a[i][0] = valid_in;
            end
            else begin
                logic signed [DATA_WIDTH-1:0] a_delay [0:i-1];
                logic a_valid_delay [0:i-1];

                always_ff @(posedge clk) begin
                    if (rst) begin
                        for (int d = 0; d < i; d++) begin
                            a_delay[d]       <= '0;
                            a_valid_delay[d] <= 1'b0;
                        end
                    end
                    else if (clear_acc) begin
                        for (int d = 0; d < i; d++)
                            a_valid_delay[d] <= 1'b0;
                    end
                    else begin
                        a_delay[0]       <= a_in[i];
                        a_valid_delay[0] <= valid_in;

                        for (int d = 1; d < i; d++) begin
                            a_delay[d]       <= a_delay[d-1];
                            a_valid_delay[d] <= a_valid_delay[d-1];
                        end
                    end
                end

                assign a_grid[i][0] = a_delay[i-1];
                assign valid_a[i][0] = a_valid_delay[i-1];
            end
        end
    endgenerate

    // B input skew: column j delayed by j cycles
    generate
        for (genvar j = 0; j < N; j++) begin : B_SKEW

            if (j == 0) begin
                assign b_grid[0][j] = b_in[j];
                assign valid_b[0][j] = valid_in;
            end
            else begin
                logic signed [DATA_WIDTH-1:0] b_delay [0:j-1];
                logic b_valid_delay [0:j-1];

                always_ff @(posedge clk) begin
                    if (rst) begin
                        for (int d = 0; d < j; d++) begin
                            b_delay[d]       <= '0;
                            b_valid_delay[d] <= 1'b0;
                        end
                    end
                    else if (clear_acc) begin
                        for (int d = 0; d < j; d++)
                            b_valid_delay[d] <= 1'b0;
                    end
                    else begin
                        b_delay[0]       <= b_in[j];
                        b_valid_delay[0] <= valid_in;

                        for (int d = 1; d < j; d++) begin
                            b_delay[d]       <= b_delay[d-1];
                            b_valid_delay[d] <= b_valid_delay[d-1];
                        end
                    end
                end

                assign b_grid[0][j] = b_delay[j-1];
                assign valid_b[0][j] = b_valid_delay[j-1];
            end
        end
    endgenerate

    // PE grid and independent valid propagation
    generate
        for (genvar r = 0; r < N; r++) begin : ROW
            for (genvar c = 0; c < N; c++) begin : COL

                // A validity follows horizontal A forwarding
                always_ff @(posedge clk) begin
                    if (rst || clear_acc)
                        valid_a[r][c+1] <= 1'b0;
                    else
                        valid_a[r][c+1] <= valid_a[r][c];
                end

                // B validity follows vertical B forwarding
                always_ff @(posedge clk) begin
                    if (rst || clear_acc)
                        valid_b[r+1][c] <= 1'b0;
                    else
                        valid_b[r+1][c] <= valid_b[r][c];
                end

                systolic_pe #(
                    .DATA_WIDTH(DATA_WIDTH),
                    .ACC_WIDTH(ACC_WIDTH)
                ) pe_inst (
                    .clk(clk),
                    .rst(rst),
                    .clear_acc(clear_acc),

                    .valid_in(valid_a[r][c] && valid_b[r][c]),

                    .a_in(a_grid[r][c]),
                    .b_in(b_grid[r][c]),

                    .a_out(a_grid[r][c+1]),
                    .b_out(b_grid[r+1][c]),

                    .valid_out(valid_grid[r][c]),
                    .acc(c_out[r][c])
                );

            end
        end
    endgenerate

endmodule
