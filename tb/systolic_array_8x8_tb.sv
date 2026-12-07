`timescale 1ns/1ps

module systolic_array_8x8_tb;

    parameter N = 8;

    // Inputs
    logic clk;
    logic rst;
    logic clear_acc;
    logic valid_in;

    logic signed [7:0] a_in [0:N-1];
    logic signed [7:0] b_in [0:N-1];

    // Outputs
    logic signed [31:0] c_out [0:N-1][0:N-1];

    // Reference matrices
    logic signed [7:0] A [0:N-1][0:N-1];
    logic signed [7:0] B [0:N-1][0:N-1];

    logic signed [31:0] expected [0:N-1][0:N-1];

    integer i, j, k;
    integer errors;

    // Latency measurement
    integer cycle_count;
    integer start_cycle;
    integer last_output_cycle;
    integer measured_latency;

    logic latency_measurement_enabled;
    logic latency_reported;

    // Throughput measurement
    integer throughput_start_cycle;
    integer throughput_second_start_cycle;
    integer throughput_interval;

    integer throughput_matrix_number;
    logic throughput_measurement_enabled;
    logic previous_valid_in;

    // DUT
    systolic_array #(
        .N(N)
    ) dut (
        .clk(clk),
        .rst(rst),
        .clear_acc(clear_acc),
        .valid_in(valid_in),
        .a_in(a_in),
        .b_in(b_in),
        .c_out(c_out)
    );

    // Clock
    initial clk = 0;
    always #5 clk = ~clk;

    // Cycle counter
    always @(posedge clk) begin
        if (rst)
            cycle_count <= 0;
        else
            cycle_count <= cycle_count + 1;
    end

    // Latency and throughput monitor
    always @(posedge clk) begin
        #1;

        if (!rst) begin

            // Latency measurement
            if (latency_measurement_enabled) begin

                if (valid_in && start_cycle == -1)
                    start_cycle = cycle_count;

                if (dut.valid_grid[7][7])
                    last_output_cycle = cycle_count;

            end

            // Throughput measurement
            if (throughput_measurement_enabled) begin

                if (valid_in && !previous_valid_in) begin

                    if (throughput_matrix_number == 0) begin
                        throughput_start_cycle = cycle_count;
                        throughput_matrix_number = 1;
                    end
                    else if (throughput_matrix_number == 1) begin
                        throughput_second_start_cycle = cycle_count;
                        throughput_matrix_number = 2;
                    end

                end

            end

        end

        previous_valid_in = valid_in;

    end

    // Calculate expected matrix
    task calculate_expected;
        begin
            for (i = 0; i < N; i++) begin
                for (j = 0; j < N; j++) begin

                    expected[i][j] = 0;

                    for (k = 0; k < N; k++)
                        expected[i][j] =
                            expected[i][j] +
                            A[i][k] * B[k][j];

                end
            end
        end
    endtask

    // Feed matrix inputs
    task run_matrix;
        begin

            // Enable latency measurement only for first matrix
            if (!latency_reported) begin
                latency_measurement_enabled = 1;
                start_cycle = -1;
                last_output_cycle = -1;
            end

            // Feed K cycles
            for (k = 0; k < N; k++) begin

                @(negedge clk);

                valid_in = 1'b1;

                for (i = 0; i < N; i++)
                    a_in[i] = A[i][k];

                for (j = 0; j < N; j++)
                    b_in[j] = B[k][j];

            end

            // Stop input stream
            @(negedge clk);
            valid_in = 1'b0;

            for (i = 0; i < N; i++)
                a_in[i] = '0;

            for (j = 0; j < N; j++)
                b_in[j] = '0;

            // Flush pipeline
            repeat (2*N+2) @(negedge clk);

            // Report latency measurement for first test only
            if (!latency_reported) begin

                latency_measurement_enabled = 0;

                if (start_cycle != -1 &&
                    last_output_cycle != -1) begin

                    measured_latency =
                        last_output_cycle - start_cycle;

                    $display("\n======================================");
                    $display("       LATENCY MEASUREMENT");
                    $display("======================================");
                    $display("First input cycle       : %0d",
                             start_cycle);
                    $display("Last output-valid cycle : %0d",
                             last_output_cycle);
                    $display("Measured cycle difference: %0d cycles",
                             measured_latency);
                    $display("======================================\n");

                end
                else begin

                    $display("\nLATENCY MEASUREMENT FAILED");
                    $display("Start cycle: %0d",
                             start_cycle);
                    $display("Last output cycle: %0d",
                             last_output_cycle);

                end

                latency_reported = 1;

            end

        end
    endtask

    // Clear accumulator
    task clear_array;
        begin

            @(negedge clk);
            clear_acc = 1'b1;

            @(negedge clk);
            clear_acc = 1'b0;

        end
    endtask

    // Check all 64 outputs
    task check_results;
        begin

            errors = 0;

            $display("\n-------- 8x8 OUTPUT CHECK --------");

            for (i = 0; i < N; i++) begin
                for (j = 0; j < N; j++) begin

                    if (c_out[i][j] !== expected[i][j]) begin

                        errors = errors + 1;

                        $display(
                            "FAIL [%0d][%0d] Expected=%0d Got=%0d",
                            i, j,
                            expected[i][j],
                            c_out[i][j]
                        );

                    end

                end
            end

            if (errors == 0)
                $display("PASS: All 64 outputs correct!");
            else
                $display("FAIL: %0d mismatches detected!", errors);

        end
    endtask

    // Initialize
    initial begin

        clk = 0;
        rst = 1;
        clear_acc = 0;
        valid_in = 0;

        cycle_count = 0;

        start_cycle = -1;
        last_output_cycle = -1;
        measured_latency = 0;

        latency_measurement_enabled = 0;
        latency_reported = 0;

        throughput_start_cycle = -1;
        throughput_second_start_cycle = -1;
        throughput_interval = -1;

        throughput_matrix_number = 0;
        throughput_measurement_enabled = 0;
        previous_valid_in = 0;

        errors = 0;

        for (i = 0; i < N; i++) begin
            a_in[i] = 0;
            b_in[i] = 0;
        end

        $dumpfile("systolic8_latency.vcd");
        $dumpvars(0, systolic_array_8x8_tb);

        // Reset
        repeat (3) @(negedge clk);
        rst = 0;

        // =====================================
        // TEST 1: Positive values
        // =====================================

        $display("\nTEST 1: Positive values");

        for (i = 0; i < N; i++) begin
            for (j = 0; j < N; j++) begin

                if (i == j)
                    A[i][j] = 8'd1;
                else
                    A[i][j] = 8'd0;

                B[i][j] = i + j + 1;

            end
        end

        calculate_expected();
        clear_array();
        run_matrix();
        check_results();

        // =====================================
        // TEST 2: Signed values
        // =====================================

        $display("\nTEST 2: Signed values");

        for (i = 0; i < N; i++) begin
            for (j = 0; j < N; j++) begin

                A[i][j] = (i+j)%5 - 2;
                B[i][j] = (i-j)%5 - 2;

            end
        end

        calculate_expected();
        clear_array();
        run_matrix();
        check_results();

        // =====================================
        // TEST 3: INT8 extreme values
        // =====================================

        $display("\nTEST 3: INT8 extreme values");

        for (i = 0; i < N; i++) begin
            for (j = 0; j < N; j++) begin

                if ((i+j)%2 == 0)
                    A[i][j] = 127;
                else
                    A[i][j] = -128;

                if ((i+j)%2 == 0)
                    B[i][j] = -128;
                else
                    B[i][j] = 127;

            end
        end

        calculate_expected();
        clear_array();
        run_matrix();
        check_results();

        // =====================================
        // TEST 4: Sequential Matrix Throughput
        // =====================================

        $display("\nTEST 4: Sequential Matrix Throughput");

        // Matrix 1
        for (i = 0; i < N; i++) begin
            for (j = 0; j < N; j++) begin

                A[i][j] = (i == j) ? 1 : 0;
                B[i][j] = i + j + 1;

            end
        end

        calculate_expected();

        throughput_matrix_number = 0;
        throughput_start_cycle = -1;
        throughput_second_start_cycle = -1;
        previous_valid_in = 0;

        throughput_measurement_enabled = 1;

        clear_array();
        run_matrix();
        check_results();

        clear_array();
        run_matrix();
        check_results();

        throughput_measurement_enabled = 0;

        // Report
        if (throughput_start_cycle != -1 &&
            throughput_second_start_cycle != -1) begin

            throughput_interval =
                throughput_second_start_cycle -
                throughput_start_cycle;

            $display("\n======================================");
            $display("   SEQUENTIAL THROUGHPUT MEASUREMENT");
            $display("======================================");
            $display("First matrix launch cycle  : %0d",
                     throughput_start_cycle);
            $display("Second matrix launch cycle : %0d",
                     throughput_second_start_cycle);
            $display("Start-to-start interval   : %0d cycles",
                     throughput_interval);
            $display("======================================\n");

        end
        else begin

            $display("\nTHROUGHPUT MEASUREMENT FAILED");
            $display("First launch: %0d",
                     throughput_start_cycle);
            $display("Second launch: %0d",
                     throughput_second_start_cycle);

        end

        $display("\n8x8 simulation completed.");

        $finish;

    end

endmodule

