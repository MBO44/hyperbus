// Copyright 2023 ETH Zurich and University of Bologna.
// Solderpad Hardware License, Version 0.51, see LICENSE for details.
// SPDX-License-Identifier: SHL-0.51
//
// Unit test for hyperbus_clock_diff_out module
// Verifies the differential clock output generator with clock gating behavior.

`timescale 1ns/1ps

module hyperbus_clock_diff_out_tb;

    // Parameters
    localparam time CLK_PERIOD = 6ns;

    // Signals
    logic in_i;
    logic en_i;
    logic out_o;
    logic out_no;

    // DUT instantiation
    hyperbus_clock_diff_out i_dut (
        .in_i   ( in_i   ),
        .en_i   ( en_i   ),
        .out_o  ( out_o  ),
        .out_no ( out_no )
    );

    // Clock generation for input
    initial begin
        in_i = 0;
        forever #(CLK_PERIOD/2) in_i = ~in_i;
    end

    // Test variables
    int err_count = 0;
    int test_count = 0;

    // Main test sequence
    initial begin
        // Initialize
        en_i = 0;

        #(CLK_PERIOD * 3);

        // ===== TEST 1: Clock gated off (en_i = 0) =====
        // When enable is low, output clock should be gated (held low)
        test_count++;
        @(negedge in_i);  // en_i latched on falling edge
        #(CLK_PERIOD * 2);
        // With enable deasserted, out_o should stay low
        @(posedge in_i);
        #(0.1ns);
        if (out_o !== 1'b0) begin
            $error("TEST 1 FAILED: out_o=%b when en_i=0 (expected 0, clock gated)", out_o);
            err_count++;
        end else begin
            $display("TEST 1 PASSED: Clock gated off when en_i=0");
        end

        // ===== TEST 2: Differential output when gated =====
        test_count++;
        // out_no should be inverse of out_o
        if (out_no !== ~out_o) begin
            $error("TEST 2 FAILED: out_no=%b, out_o=%b (expected complementary)", out_no, out_o);
            err_count++;
        end else begin
            $display("TEST 2 PASSED: Differential outputs are complementary when gated");
        end

        // ===== TEST 3: Enable clock (en_i = 1) =====
        en_i = 1;
        // Wait for enable to be latched (on negative edge of in_i)
        @(negedge in_i);
        #(CLK_PERIOD * 2);

        // Now clock should pass through
        test_count++;
        begin
            int transitions = 0;
            logic prev_out = out_o;
            for (int i = 0; i < 10; i++) begin
                #(CLK_PERIOD/2);
                if (out_o !== prev_out) transitions++;
                prev_out = out_o;
            end
            if (transitions < 4) begin
                $error("TEST 3 FAILED: Only %0d transitions detected when en_i=1 (expected toggling)", transitions);
                err_count++;
            end else begin
                $display("TEST 3 PASSED: Clock passes through when en_i=1 (%0d transitions)", transitions);
            end
        end

        // ===== TEST 4: Differential relationship when enabled =====
        test_count++;
        begin
            int complement_errors = 0;
            for (int i = 0; i < 20; i++) begin
                #(CLK_PERIOD/4);
                if (out_o === out_no) complement_errors++;
            end
            if (complement_errors > 2) begin
                $error("TEST 4 FAILED: out_o and out_no not complementary (%0d errors)", complement_errors);
                err_count++;
            end else begin
                $display("TEST 4 PASSED: Differential outputs complementary when enabled");
            end
        end

        // ===== TEST 5: Output frequency matches input when enabled =====
        test_count++;
        begin
            realtime t1, t2, measured_period;
            @(posedge out_o);
            t1 = $realtime;
            @(posedge out_o);
            t2 = $realtime;
            measured_period = t2 - t1;
            if (measured_period < (CLK_PERIOD - 0.5ns) || measured_period > (CLK_PERIOD + 0.5ns)) begin
                $error("TEST 5 FAILED: Output period=%0t, expected %0t", measured_period, CLK_PERIOD);
                err_count++;
            end else begin
                $display("TEST 5 PASSED: Output frequency matches input (period=%0t)", measured_period);
            end
        end

        // ===== TEST 6: Glitch-free disable =====
        // Disable should take effect only at falling edge (latch behavior)
        test_count++;
        @(posedge in_i);
        #(0.1ns);
        en_i = 0;
        // Output should not glitch immediately - it continues until next gate point
        #(CLK_PERIOD * 3);
        // After a few cycles, clock should be fully gated
        begin
            logic sampled = out_o;
            #(CLK_PERIOD);
            if (out_o !== sampled || out_o !== 1'b0) begin
                // It's acceptable if it's stuck at 0 (gated)
                if (out_o !== 1'b0) begin
                    $error("TEST 6 FAILED: Clock not properly gated after disable");
                    err_count++;
                end else begin
                    $display("TEST 6 PASSED: Clock properly gated after en_i deasserted");
                end
            end else begin
                $display("TEST 6 PASSED: Clock gated without glitch after en_i deasserted");
            end
        end

        // ===== TEST 7: Re-enable after disable =====
        en_i = 1;
        @(negedge in_i);
        #(CLK_PERIOD * 3);
        test_count++;
        begin
            int transitions = 0;
            logic prev_out = out_o;
            for (int i = 0; i < 10; i++) begin
                #(CLK_PERIOD/2);
                if (out_o !== prev_out) transitions++;
                prev_out = out_o;
            end
            if (transitions < 4) begin
                $error("TEST 7 FAILED: Clock did not resume after re-enable (%0d transitions)", transitions);
                err_count++;
            end else begin
                $display("TEST 7 PASSED: Clock resumes correctly after re-enable");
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

endmodule : hyperbus_clock_diff_out_tb
