`timescale 1ns/1ps

module systolic_array_requant_8x8_tb;

    parameter N = 8;

    logic clk;
    logic rst;
    logic clear_acc;
    logic valid_in;

    logic signed [7:0] a_in [0:N-1];
    logic signed [7:0] b_in [0:N-1];

    logic signed [31:0] bias [0:N-1][0:N-1];
    logic signed [31:0] multiplier;
    logic signed [7:0] zero_point;
    logic relu_enable;

    logic signed [31:0] c_out [0:N-1][0:N-1];
    logic signed [7:0] q_out [0:N-1][0:N-1];

    integer A [0:N-1][0:N-1];
    integer B [0:N-1][0:N-1];
    integer expected [0:N-1][0:N-1];

    integer r, c, k;
    integer errors;
    integer total_errors;

    // =========================================================
    // DUT
    // =========================================================

    systolic_array_requant #(
        .N(N),
        .DATA_WIDTH(8),
        .ACC_WIDTH(32)
    ) dut (
        .clk(clk),
        .rst(rst),
        .clear_acc(clear_acc),
        .valid_in(valid_in),
        .a_in(a_in),
        .b_in(b_in),
        .bias(bias),
        .multiplier(multiplier),
        .zero_point(zero_point),
        .relu_enable(relu_enable),
        .c_out(c_out),
        .q_out(q_out)
    );

    // Clock
    initial clk = 0;
    always #5 clk = ~clk;

    // =========================================================
    // Reference quantization model
    // =========================================================

    function automatic integer quant_model(
        input integer accumulator,
        input integer bias_value,
        input integer multiplier_value,
        input integer zp,
        input integer relu
    );

        longint signed value;
        longint signed product;
        longint signed rounded;
        longint signed result;

        begin
            value = accumulator + bias_value;
            product = value * multiplier_value;

            // Q15 rounding: ties away from zero
            if (product >= 0)
                rounded = (product + 16384) >>> 15;
            else
                rounded = -(((-product) + 16384) >>> 15);

            // ReLU
            if (relu && rounded < 0)
                result = zp;
            else
                result = rounded + zp;

            // INT8 saturation
            if (result > 127)
                result = 127;
            else if (result < -128)
                result = -128;

            quant_model = result;
        end
    endfunction

    // =========================================================
    // Calculate expected matrix multiplication
    // =========================================================

    task calculate_expected;
        begin
            for (r = 0; r < N; r++) begin
                for (c = 0; c < N; c++) begin

                    expected[r][c] = 0;

                    for (k = 0; k < N; k++)
                        expected[r][c] =
                            expected[r][c] + A[r][k] * B[k][c];

                end
            end
        end
    endtask

    // =========================================================
    // Clear array
    // =========================================================

    task clear_array;
        begin
            @(negedge clk);
            clear_acc = 1'b1;
            valid_in = 1'b0;

            @(negedge clk);
            clear_acc = 1'b0;

            repeat (2) @(negedge clk);
        end
    endtask

    // =========================================================
    // Feed matrix
    // =========================================================

    task run_matrix;
        begin

            for (k = 0; k < N; k++) begin

                @(negedge clk);

                valid_in = 1'b1;

                for (r = 0; r < N; r++)
                    a_in[r] = A[r][k];

                for (c = 0; c < N; c++)
                    b_in[c] = B[k][c];

            end

            // Stop input stream
            @(negedge clk);

            valid_in = 1'b0;

            for (r = 0; r < N; r++) begin
                a_in[r] = 0;
                b_in[r] = 0;
            end

            // Drain pipeline
            repeat (2*N+2) @(negedge clk);

        end
    endtask

    // =========================================================
    // Verify all 64 outputs
    // =========================================================

    task check_results;
        integer expected_q;
        begin

            errors = 0;

            #1;

            $display("\n-------- 8x8 INTEGRATION CHECK --------");

            for (r = 0; r < N; r++) begin
                for (c = 0; c < N; c++) begin

                    expected_q = quant_model(
                        expected[r][c],
                        bias[r][c],
                        multiplier,
                        zero_point,
                        relu_enable
                    );

                    if (c_out[r][c] !== expected[r][c]) begin

                        $display(
                            "FAIL ACC [%0d][%0d] Got=%0d Expected=%0d",
                            r, c, c_out[r][c], expected[r][c]
                        );

                        errors = errors + 1;

                    end
                    else if (q_out[r][c] !== expected_q) begin

                        $display(
                            "FAIL Q [%0d][%0d] Got=%0d Expected=%0d",
                            r, c, q_out[r][c], expected_q
                        );

                        errors = errors + 1;

                    end

                end
            end

            total_errors = total_errors + errors;

            if (errors == 0)
                $display("PASS: All 64 ACC and QUANT outputs correct");
            else
                $display("FAIL: %0d mismatches", errors);

        end
    endtask

    // =========================================================
    // Main test sequence
    // =========================================================

    initial begin

        $dumpfile("systolic_requant_8x8.vcd");
        $dumpvars(0, systolic_array_requant_8x8_tb);

        total_errors = 0;

        rst = 1;
        clear_acc = 0;
        valid_in = 0;

        multiplier = 32768;
        zero_point = 0;
        relu_enable = 0;

        // Initialize
        for (r = 0; r < N; r++) begin

            a_in[r] = 0;
            b_in[r] = 0;

            for (c = 0; c < N; c++) begin
                A[r][c] = 0;
                B[r][c] = 0;
                bias[r][c] = 0;
                expected[r][c] = 0;
            end

        end

        repeat (3) @(negedge clk);
        rst = 0;

        // =====================================================
        // TEST 1: Identity matrix
        // =====================================================

        $display("\n==================================");
        $display("TEST 1: IDENTITY MATRIX");
        $display("==================================");

        for (r = 0; r < N; r++)
            A[r][r] = 1;

        for (r = 0; r < N; r++)
            for (c = 0; c < N; c++)
                B[r][c] = r*N+c+1;

        calculate_expected();

        clear_array();
        run_matrix();
        check_results();

        // =====================================================
        // TEST 2: Signed arithmetic
        // =====================================================

        $display("\n==================================");
        $display("TEST 2: SIGNED VALUES");
        $display("==================================");

        for (r = 0; r < N; r++) begin
            for (c = 0; c < N; c++) begin

                A[r][c] = ((r*17+c*7)%255)-127;
                B[r][c] = ((r*11+c*13)%255)-127;

                bias[r][c] = (r-c)*10;

            end
        end

        multiplier = 32768;
        zero_point = 0;
        relu_enable = 0;

        calculate_expected();

        clear_array();
        run_matrix();
        check_results();

        // =====================================================
        // TEST 3: INT8 extreme values
        // =====================================================

        $display("\n==================================");
        $display("TEST 3: INT8 EXTREMES");
        $display("==================================");

        for (r = 0; r < N; r++) begin
            for (c = 0; c < N; c++) begin

                A[r][c] = (r%2 == 0) ? -128 : 127;
                B[r][c] = (c%2 == 0) ? -128 : 127;

                bias[r][c] = 0;

            end
        end

        calculate_expected();

        clear_array();
        run_matrix();
        check_results();

        // =====================================================
        // TEST 4: Scaling by 0.5
        // =====================================================

        $display("\n==================================");
        $display("TEST 4: Q15 SCALE 0.5");
        $display("==================================");

        multiplier = 16384;

        check_results();

        // =====================================================
        // TEST 5: ReLU
        // =====================================================

        $display("\n==================================");
        $display("TEST 5: RELU");
        $display("==================================");

        multiplier = 32768;
        relu_enable = 1;

        check_results();

        // =====================================================
        // TEST 6: Zero point
        // =====================================================

        $display("\n==================================");
        $display("TEST 6: ZERO POINT");
        $display("==================================");

        relu_enable = 0;
        zero_point = 20;

        check_results();

        // =====================================================
        // TEST 7: Positive saturation
        // =====================================================

        $display("\n==================================");
        $display("TEST 7: POSITIVE SATURATION");
        $display("==================================");

        zero_point = 0;

        for (r = 0; r < N; r++)
            for (c = 0; c < N; c++)
                bias[r][c] = 100000;

        check_results();

        // =====================================================
        // TEST 8: Negative saturation
        // =====================================================

        $display("\n==================================");
        $display("TEST 8: NEGATIVE SATURATION");
        $display("==================================");

        for (r = 0; r < N; r++)
            for (c = 0; c < N; c++)
                bias[r][c] = -100000;

        check_results();

        // =====================================================
        // FINAL REPORT
        // =====================================================

        $display("\n==================================");
        $display("FINAL 8x8 REPORT");
        $display("==================================");

        if (total_errors == 0)
            $display("OVERALL RESULT: PASS");
        else
            $display("OVERALL RESULT: FAIL");

        $display("Total errors: %0d", total_errors);

        $display("==================================");

        $finish;

    end

endmodule
