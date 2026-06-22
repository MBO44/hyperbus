// Copyright 2023 ETH Zurich and University of Bologna.
// Solderpad Hardware License, Version 0.51, see LICENSE for details.
// SPDX-License-Identifier: SHL-0.51
//
// Unit test for hyperbus_ddr_out module
// Verifies DDR output behavior: d0_i is output on posedge, d1_i on negedge.

`timescale 1ns/1ps

module hyperbus_ddr_out_tb;

    // Parameters
    localparam time CLK_PERIOD = 6ns;

    // Signals
    logic clk_i;
    logic rst_ni;
    logic d0_i;
    logic d1_i;
    logic q_o;

    // DUT instantiation (default Init = 0)
    hyperbus_ddr_out #(
        .Init ( 1'b0 )
    ) i_dut (
        .clk_i  ( clk_i  ),
        .rst_ni ( rst_ni ),
        .d0_i   ( d0_i   ),
        .d1_i   ( d1_i   ),
        .q_o    ( q_o    )
    );

    // Second DUT with Init=1 for reset value testing
    logic q_o_init1;
    hyperbus_ddr_out #(
        .Init ( 1'b1 )
    ) i_dut_init1 (
        .clk_i  ( clk_i      ),
        .rst_ni ( rst_ni     ),
        .d0_i   ( d0_i       ),
        .d1_i   ( d1_i       ),
        .q_o    ( q_o_init1  )
    );

    // Clock generation
    initial begin
        clk_i = 0;
        forever #(CLK_PERIOD/2) clk_i = ~clk_i;
    end

    // Test variables
    int err_count = 0;
    int test_count = 0;

    // Main test sequence
    initial begin
        // Initialize
        rst_ni = 0;
        d0_i = 0;
        d1_i = 0;

        // ===== TEST 1: Reset behavior (Init=0) =====
        #(CLK_PERIOD * 3);
        test_count++;
        // During reset, internal q0 and q1 should be Init=0
        // q_o = mux(clk_i, q1, q0) - both are 0 so output should be 0
        if (q_o !== 1'b0) begin
            $error("TEST 1 FAILED: q_o=%b during reset with Init=0 (expected 0)", q_o);
            err_count++;
        end else begin
            $display("TEST 1 PASSED: q_o=0 during reset with Init=0");
        end

        // ===== TEST 2: Reset behavior (Init=1) =====
        test_count++;
        if (q_o_init1 !== 1'b1) begin
            $error("TEST 2 FAILED: q_o=%b during reset with Init=1 (expected 1)", q_o_init1);
            err_count++;
        end else begin
            $display("TEST 2 PASSED: q_o=1 during reset with Init=1");
        end

        // Deassert reset
        @(posedge clk_i);
        rst_ni = 1;
        #(CLK_PERIOD * 2);

        // ===== TEST 3: Basic DDR - d0=1, d1=0 =====
        // d0_i should appear when clk is high, d1_i when clk is low
        d0_i = 1;
        d1_i = 0;
        @(posedge clk_i);  // Latch d0=1, d1=0
        #(CLK_PERIOD);     // Wait for values to propagate

        // Sample during clk high phase (q_o should be q0 = d0_i = 1)
        @(posedge clk_i);
        #(0.1ns);
        test_count++;
        if (q_o !== 1'b1) begin
            $error("TEST 3 FAILED: q_o=%b when clk high with d0=1 (expected 1)", q_o);
            err_count++;
        end else begin
            $display("TEST 3 PASSED: q_o=1 when clk high (d0=1)");
        end

        // Sample during clk low phase (q_o should be q1 = d1_i = 0)
        @(negedge clk_i);
        #(0.1ns);
        test_count++;
        if (q_o !== 1'b0) begin
            $error("TEST 4 FAILED: q_o=%b when clk low with d1=0 (expected 0)", q_o);
            err_count++;
        end else begin
            $display("TEST 4 PASSED: q_o=0 when clk low (d1=0)");
        end

        // ===== TEST 5: DDR - d0=0, d1=1 =====
        d0_i = 0;
        d1_i = 1;
        @(posedge clk_i);  // Latch new values
        #(CLK_PERIOD);

        @(posedge clk_i);
        #(0.1ns);
        test_count++;
        if (q_o !== 1'b0) begin
            $error("TEST 5 FAILED: q_o=%b when clk high with d0=0 (expected 0)", q_o);
            err_count++;
        end else begin
            $display("TEST 5 PASSED: q_o=0 when clk high (d0=0)");
        end

        @(negedge clk_i);
        #(0.1ns);
        test_count++;
        if (q_o !== 1'b1) begin
            $error("TEST 6 FAILED: q_o=%b when clk low with d1=1 (expected 1)", q_o);
            err_count++;
        end else begin
            $display("TEST 6 PASSED: q_o=1 when clk low (d1=1)");
        end

        // ===== TEST 7: DDR - d0=1, d1=1 (both high) =====
        d0_i = 1;
        d1_i = 1;
        @(posedge clk_i);
        #(CLK_PERIOD);

        @(posedge clk_i);
        #(0.1ns);
        test_count++;
        if (q_o !== 1'b1) begin
            $error("TEST 7 FAILED: q_o=%b when clk high with d0=1,d1=1 (expected 1)", q_o);
            err_count++;
        end else begin
            $display("TEST 7 PASSED: q_o=1 when clk high (d0=1, d1=1)");
        end

        @(negedge clk_i);
        #(0.1ns);
        test_count++;
        if (q_o !== 1'b1) begin
            $error("TEST 8 FAILED: q_o=%b when clk low with d0=1,d1=1 (expected 1)", q_o);
            err_count++;
        end else begin
            $display("TEST 8 PASSED: q_o=1 when clk low (d0=1, d1=1)");
        end

        // ===== TEST 9: DDR - d0=0, d1=0 (both low) =====
        d0_i = 0;
        d1_i = 0;
        @(posedge clk_i);
        #(CLK_PERIOD);

        @(posedge clk_i);
        #(0.1ns);
        test_count++;
        if (q_o !== 1'b0) begin
            $error("TEST 9 FAILED: q_o=%b when clk high with d0=0,d1=0 (expected 0)", q_o);
            err_count++;
        end else begin
            $display("TEST 9 PASSED: q_o=0 when clk high (d0=0, d1=0)");
        end

        @(negedge clk_i);
        #(0.1ns);
        test_count++;
        if (q_o !== 1'b0) begin
            $error("TEST 10 FAILED: q_o=%b when clk low with d0=0,d1=0 (expected 0)", q_o);
            err_count++;
        end else begin
            $display("TEST 10 PASSED: q_o=0 when clk low (d0=0, d1=0)");
        end

        // ===== TEST 11: Toggling pattern (simulates real data) =====
        begin
            int toggle_errors = 0;
            for (int i = 0; i < 16; i++) begin
                d0_i = i[0];
                d1_i = ~i[0];
                @(posedge clk_i);
            end
            // After last posedge, let values settle
            #(CLK_PERIOD);
            // Verify final state matches last written values
            @(posedge clk_i);
            #(0.1ns);
            test_count++;
            // Last d0_i written was 15[0]=1, d1_i was 0
            if (q_o !== d0_i) begin
                $error("TEST 11 FAILED: Final q_o=%b, expected d0=%b during clk high", q_o, d0_i);
                err_count++;
            end else begin
                $display("TEST 11 PASSED: Toggling pattern handled correctly");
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

endmodule : hyperbus_ddr_out_tb
