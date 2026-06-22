// Copyright 2023 ETH Zurich and University of Bologna.
// Solderpad Hardware License, Version 0.51, see LICENSE for details.
// SPDX-License-Identifier: SHL-0.51
//
// Unit test for hyperbus_clk_gen module
// Verifies that the clock generator produces 4 phase-shifted clocks
// at half the input frequency with correct phase relationships.

`timescale 1ns/1ps

module hyperbus_clk_gen_tb;

    // Parameters
    localparam time CLK_PERIOD = 6ns;  // Input clock period (matching PHY_TCK)
    localparam int unsigned NUM_CYCLES = 100;

    // Signals
    logic clk_i;
    logic rst_ni;
    logic clk0_o;
    logic clk90_o;
    logic clk180_o;
    logic clk270_o;
    logic rst_no;

    // DUT instantiation
    hyperbus_clk_gen i_dut (
        .clk_i    ( clk_i    ),
        .rst_ni   ( rst_ni   ),
        .clk0_o   ( clk0_o   ),
        .clk90_o  ( clk90_o  ),
        .clk180_o ( clk180_o ),
        .clk270_o ( clk270_o ),
        .rst_no   ( rst_no   )
    );

    // Clock generation
    initial begin
        clk_i = 0;
        forever #(CLK_PERIOD/2) clk_i = ~clk_i;
    end

    // Test variables
    int err_count = 0;
    int test_count = 0;

    // Edge detection for phase measurement
    realtime clk0_posedge_time;
    realtime clk90_posedge_time;
    realtime clk180_posedge_time;
    realtime clk270_posedge_time;

    // Track posedges of output clocks
    always @(posedge clk0_o) begin
        clk0_posedge_time = $realtime;
    end

    always @(posedge clk90_o) begin
        clk90_posedge_time = $realtime;
    end

    always @(posedge clk180_o) begin
        clk180_posedge_time = $realtime;
    end

    always @(posedge clk270_o) begin
        clk270_posedge_time = $realtime;
    end

    // Main test sequence
    initial begin
        // Initialize
        rst_ni = 0;

        // Apply reset
        #(CLK_PERIOD * 5);
        rst_ni = 1;

        // Wait for clocks to stabilize
        #(CLK_PERIOD * 20);

        // ===== TEST 1: Reset output passthrough =====
        test_count++;
        if (rst_no !== 1'b1) begin
            $error("TEST 1 FAILED: rst_no should be high after reset deassert, got %b", rst_no);
            err_count++;
        end else begin
            $display("TEST 1 PASSED: rst_no correctly passes through rst_ni");
        end

        // ===== TEST 2: Output frequency is half of input =====
        // Measure period of clk0_o
        begin
            realtime t1, t2, measured_period;
            @(posedge clk0_o);
            t1 = $realtime;
            @(posedge clk0_o);
            t2 = $realtime;
            measured_period = t2 - t1;
            test_count++;
            // Output period should be 2x input period (frequency halved)
            if (measured_period < (2*CLK_PERIOD - 0.1ns) || measured_period > (2*CLK_PERIOD + 0.1ns)) begin
                $error("TEST 2 FAILED: clk0_o period = %0t, expected %0t", measured_period, 2*CLK_PERIOD);
                err_count++;
            end else begin
                $display("TEST 2 PASSED: clk0_o period = %0t (expected %0t)", measured_period, 2*CLK_PERIOD);
            end
        end

        // ===== TEST 3: clk180 is inverted version of clk0 =====
        // At any sampling point, clk0 and clk180 should be complementary
        #(CLK_PERIOD * 5);
        begin
            int mismatch_count = 0;
            for (int i = 0; i < 20; i++) begin
                @(posedge clk_i);
                #(0.1ns); // small delay to avoid metastability
                if (clk0_o === clk180_o) begin
                    mismatch_count++;
                end
            end
            test_count++;
            if (mismatch_count > 2) begin  // Allow a couple of transient mismatches
                $error("TEST 3 FAILED: clk0 and clk180 not complementary (%0d mismatches)", mismatch_count);
                err_count++;
            end else begin
                $display("TEST 3 PASSED: clk0 and clk180 are complementary");
            end
        end

        // ===== TEST 4: clk90 and clk270 are complementary =====
        begin
            int mismatch_count = 0;
            for (int i = 0; i < 20; i++) begin
                @(posedge clk_i);
                #(0.1ns);
                if (clk90_o === clk270_o) begin
                    mismatch_count++;
                end
            end
            test_count++;
            if (mismatch_count > 2) begin
                $error("TEST 4 FAILED: clk90 and clk270 not complementary (%0d mismatches)", mismatch_count);
                err_count++;
            end else begin
                $display("TEST 4 PASSED: clk90 and clk270 are complementary");
            end
        end

        // ===== TEST 5: Phase relationship between clk0 and clk90 =====
        // clk90 should lag clk0 by 90 degrees (= quarter of output period = half of input period)
        begin
            realtime edge0, edge90, phase_diff;
            realtime expected_phase = CLK_PERIOD / 2.0; // 90 deg of output = half input period
            @(posedge clk0_o);
            edge0 = $realtime;
            @(posedge clk90_o);
            edge90 = $realtime;
            phase_diff = edge90 - edge0;
            test_count++;
            // Allow half-cycle tolerance
            if (phase_diff < (expected_phase - 0.5ns) || phase_diff > (expected_phase + 0.5ns)) begin
                $error("TEST 5 FAILED: Phase diff clk0->clk90 = %0t, expected ~%0t", phase_diff, expected_phase);
                err_count++;
            end else begin
                $display("TEST 5 PASSED: Phase diff clk0->clk90 = %0t (expected ~%0t)", phase_diff, expected_phase);
            end
        end

        // ===== TEST 6: Reset behavior =====
        // Assert reset and verify outputs go to known state
        rst_ni = 0;
        #(CLK_PERIOD * 3);
        test_count++;
        if (clk0_o !== 1'b0 || clk90_o !== 1'b0) begin
            $error("TEST 6 FAILED: clk0_o=%b, clk90_o=%b during reset (expected 0,0)", clk0_o, clk90_o);
            err_count++;
        end else begin
            $display("TEST 6 PASSED: clk0_o and clk90_o are 0 during reset");
        end

        test_count++;
        if (clk180_o !== 1'b1 || clk270_o !== 1'b1) begin
            $error("TEST 7 FAILED: clk180_o=%b, clk270_o=%b during reset (expected 1,1)", clk180_o, clk270_o);
            err_count++;
        end else begin
            $display("TEST 7 PASSED: clk180_o and clk270_o are 1 during reset");
        end

        // ===== TEST 7: Recovery from reset =====
        rst_ni = 1;
        #(CLK_PERIOD * 20);
        begin
            realtime t1, t2, measured_period;
            @(posedge clk0_o);
            t1 = $realtime;
            @(posedge clk0_o);
            t2 = $realtime;
            measured_period = t2 - t1;
            test_count++;
            if (measured_period < (2*CLK_PERIOD - 0.1ns) || measured_period > (2*CLK_PERIOD + 0.1ns)) begin
                $error("TEST 8 FAILED: clk0_o period after re-reset = %0t", measured_period);
                err_count++;
            end else begin
                $display("TEST 8 PASSED: Clock recovers correctly after reset deassert");
            end
        end

        // Summary
        #(CLK_PERIOD * 5);
        $display("==================================");
        if (err_count == 0) begin
            $display("ALL %0d TESTS PASSED", test_count);
        end else begin
            $display("FAILED: %0d/%0d tests failed", err_count, test_count);
        end
        $display("==================================");
        $finish;
    end

    // Timeout watchdog
    initial begin
        #(CLK_PERIOD * 500);
        $error("TIMEOUT: Simulation did not complete in time");
        $finish;
    end

endmodule : hyperbus_clk_gen_tb
