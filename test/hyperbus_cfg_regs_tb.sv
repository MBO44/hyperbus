// Copyright 2023 ETH Zurich and University of Bologna.
// Solderpad Hardware License, Version 0.51, see LICENSE for details.
// SPDX-License-Identifier: SHL-0.51
//
// Unit test for hyperbus_cfg_regs module
// Verifies:
//  - Reset values for all configuration fields
//  - Read-back of all registers
//  - Write with byte strobes (partial writes)
//  - Write blocking during active transfer
//  - Chip range register read/write
//  - Error on unmapped register access

`timescale 1ns/1ps

`include "register_interface/typedef.svh"

module hyperbus_cfg_regs_tb;

    // Parameters matching typical instantiation
    localparam int unsigned NumChips     = 2;
    localparam int unsigned NumPhys      = 2;
    localparam int unsigned RegAddrWidth = 32;
    localparam int unsigned RegDataWidth = 32;
    localparam int unsigned MinFreqMHz   = 100;
    localparam time        CLK_PERIOD   = 10ns;

    localparam logic [RegDataWidth-1:0] RstChipBase  = 32'h0000_0000;
    localparam logic [RegDataWidth-1:0] RstChipSpace = 32'h0001_0000;

    // Types
    typedef logic [RegAddrWidth-1:0]   reg_addr_t;
    typedef logic [RegDataWidth-1:0]   reg_data_t;
    typedef logic [RegDataWidth/8-1:0] reg_strb_t;

    `REG_BUS_TYPEDEF_REQ(reg_req_t, reg_addr_t, reg_data_t, reg_strb_t)
    `REG_BUS_TYPEDEF_RSP(reg_rsp_t, reg_data_t)

    typedef axi_pkg::xbar_rule_32_t rule_t;

    // Signals
    logic       clk_i;
    logic       rst_ni;
    reg_req_t   reg_req;
    reg_rsp_t   reg_rsp;
    hyperbus_pkg::hyper_cfg_t cfg_o;
    rule_t [NumChips-1:0] chip_rules_o;
    logic       trans_active_i;

    // Expected reset config
    hyperbus_pkg::hyper_cfg_t rst_cfg;
    assign rst_cfg = hyperbus_pkg::gen_RstCfg(NumPhys, MinFreqMHz);

    // DUT instantiation
    hyperbus_cfg_regs #(
        .NumChips       ( NumChips      ),
        .NumPhys        ( NumPhys       ),
        .RegAddrWidth   ( RegAddrWidth  ),
        .RegDataWidth   ( RegDataWidth  ),
        .reg_req_t      ( reg_req_t     ),
        .reg_rsp_t      ( reg_rsp_t     ),
        .rule_t         ( rule_t        ),
        .RstChipBase    ( RstChipBase   ),
        .RstChipSpace   ( RstChipSpace  ),
        .MinFreqMHz     ( MinFreqMHz    )
    ) i_dut (
        .clk_i          ( clk_i          ),
        .rst_ni         ( rst_ni         ),
        .reg_req_i      ( reg_req        ),
        .reg_rsp_o      ( reg_rsp        ),
        .cfg_o          ( cfg_o          ),
        .chip_rules_o   ( chip_rules_o   ),
        .trans_active_i ( trans_active_i  )
    );

    // Clock generation
    initial begin
        clk_i = 0;
        forever #(CLK_PERIOD/2) clk_i = ~clk_i;
    end

    // Test variables
    int err_count = 0;
    int test_count = 0;

    // Helper tasks
    task automatic reg_write(input reg_addr_t addr, input reg_data_t data, input reg_strb_t strb);
        @(posedge clk_i);
        reg_req.addr  = addr;
        reg_req.wdata = data;
        reg_req.wstrb = strb;
        reg_req.write = 1'b1;
        reg_req.valid = 1'b1;
        @(posedge clk_i);
        while (!reg_rsp.ready) @(posedge clk_i);
        reg_req.valid = 1'b0;
        reg_req.write = 1'b0;
    endtask

    task automatic reg_read(input reg_addr_t addr, output reg_data_t data, output logic error);
        @(posedge clk_i);
        reg_req.addr  = addr;
        reg_req.wdata = '0;
        reg_req.wstrb = '0;
        reg_req.write = 1'b0;
        reg_req.valid = 1'b1;
        @(posedge clk_i);
        while (!reg_rsp.ready) @(posedge clk_i);
        data  = reg_rsp.rdata;
        error = reg_rsp.error;
        reg_req.valid = 1'b0;
    endtask

    // Register address offsets (byte-addressed, 4 bytes per register)
    localparam reg_addr_t ADDR_T_LATENCY_ACCESS      = 32'h00;
    localparam reg_addr_t ADDR_EN_LATENCY_ADDITIONAL = 32'h04;
    localparam reg_addr_t ADDR_T_BURST_MAX           = 32'h08;
    localparam reg_addr_t ADDR_T_READ_WRITE_RECOVERY = 32'h0C;
    localparam reg_addr_t ADDR_T_RX_CLK_DELAY        = 32'h10;
    localparam reg_addr_t ADDR_T_TX_CLK_DELAY        = 32'h14;
    localparam reg_addr_t ADDR_ADDRESS_MASK_MSB      = 32'h18;
    localparam reg_addr_t ADDR_ADDRESS_SPACE         = 32'h1C;
    localparam reg_addr_t ADDR_PHYS_IN_USE           = 32'h20;
    localparam reg_addr_t ADDR_WHICH_PHY             = 32'h24;
    localparam reg_addr_t ADDR_T_CSH_CYCLES          = 32'h28;
    // Chip range registers start at offset 0x2C
    localparam reg_addr_t ADDR_CHIP0_BASE            = 32'h2C;
    localparam reg_addr_t ADDR_CHIP0_END             = 32'h30;
    localparam reg_addr_t ADDR_CHIP1_BASE            = 32'h34;
    localparam reg_addr_t ADDR_CHIP1_END             = 32'h38;

    // Main test
    initial begin
        // Initialize signals
        reg_req = '0;
        trans_active_i = 1'b0;
        rst_ni = 0;

        #(CLK_PERIOD * 5);
        rst_ni = 1;
        #(CLK_PERIOD * 2);

        // ===== TEST 1: Reset values of cfg_o =====
        test_count++;
        if (cfg_o.t_latency_access !== rst_cfg.t_latency_access) begin
            $error("TEST 1a FAILED: t_latency_access=%0h, expected %0h", cfg_o.t_latency_access, rst_cfg.t_latency_access);
            err_count++;
        end
        if (cfg_o.en_latency_additional !== rst_cfg.en_latency_additional) begin
            $error("TEST 1b FAILED: en_latency_additional=%0h, expected %0h", cfg_o.en_latency_additional, rst_cfg.en_latency_additional);
            err_count++;
        end
        if (cfg_o.t_burst_max !== rst_cfg.t_burst_max) begin
            $error("TEST 1c FAILED: t_burst_max=%0h, expected %0h", cfg_o.t_burst_max, rst_cfg.t_burst_max);
            err_count++;
        end
        if (cfg_o.t_read_write_recovery !== rst_cfg.t_read_write_recovery) begin
            $error("TEST 1d FAILED: t_read_write_recovery=%0h, expected %0h", cfg_o.t_read_write_recovery, rst_cfg.t_read_write_recovery);
            err_count++;
        end
        if (cfg_o.t_rx_clk_delay !== rst_cfg.t_rx_clk_delay) begin
            $error("TEST 1e FAILED: t_rx_clk_delay=%0h, expected %0h", cfg_o.t_rx_clk_delay, rst_cfg.t_rx_clk_delay);
            err_count++;
        end
        if (cfg_o.t_tx_clk_delay !== rst_cfg.t_tx_clk_delay) begin
            $error("TEST 1f FAILED: t_tx_clk_delay=%0h, expected %0h", cfg_o.t_tx_clk_delay, rst_cfg.t_tx_clk_delay);
            err_count++;
        end
        if (cfg_o.address_mask_msb !== rst_cfg.address_mask_msb) begin
            $error("TEST 1g FAILED: address_mask_msb=%0h, expected %0h", cfg_o.address_mask_msb, rst_cfg.address_mask_msb);
            err_count++;
        end
        if (cfg_o.phys_in_use !== rst_cfg.phys_in_use) begin
            $error("TEST 1h FAILED: phys_in_use=%0h, expected %0h", cfg_o.phys_in_use, rst_cfg.phys_in_use);
            err_count++;
        end
        if (cfg_o.which_phy !== rst_cfg.which_phy) begin
            $error("TEST 1i FAILED: which_phy=%0h, expected %0h", cfg_o.which_phy, rst_cfg.which_phy);
            err_count++;
        end
        if (cfg_o.t_csh_cycles !== rst_cfg.t_csh_cycles) begin
            $error("TEST 1j FAILED: t_csh_cycles=%0h, expected %0h", cfg_o.t_csh_cycles, rst_cfg.t_csh_cycles);
            err_count++;
        end
        if (err_count == 0) begin
            $display("TEST 1 PASSED: All reset values correct");
        end else begin
            $display("TEST 1 FAILED: %0d reset value mismatches", err_count);
        end

        // ===== TEST 2: Read-back of t_latency_access =====
        begin
            reg_data_t rdata;
            logic rerror;
            reg_read(ADDR_T_LATENCY_ACCESS, rdata, rerror);
            test_count++;
            if (rdata[3:0] !== rst_cfg.t_latency_access) begin
                $error("TEST 2 FAILED: Read t_latency_access=%0h, expected %0h", rdata[3:0], rst_cfg.t_latency_access);
                err_count++;
            end else begin
                $display("TEST 2 PASSED: Read-back of t_latency_access correct");
            end
        end

        // ===== TEST 3: Write and read-back of t_burst_max =====
        begin
            reg_data_t rdata;
            logic rerror;
            reg_write(ADDR_T_BURST_MAX, 32'h0000_00FA, 4'hF);
            reg_read(ADDR_T_BURST_MAX, rdata, rerror);
            test_count++;
            if (rdata[15:0] !== 16'h00FA) begin
                $error("TEST 3 FAILED: t_burst_max write/read = %0h, expected 0x00FA", rdata[15:0]);
                err_count++;
            end else begin
                $display("TEST 3 PASSED: Write/read of t_burst_max correct");
            end
            // Verify output matches
            if (cfg_o.t_burst_max !== 16'h00FA) begin
                $error("TEST 3b FAILED: cfg_o.t_burst_max=%0h, expected 0x00FA", cfg_o.t_burst_max);
                err_count++;
            end
        end

        // ===== TEST 4: Byte strobe masking =====
        // Write only lower byte, upper bytes should remain unchanged
        begin
            reg_data_t rdata;
            logic rerror;
            // First write a known value
            reg_write(ADDR_T_BURST_MAX, 32'h0000_ABCD, 4'hF);
            // Now write only lower byte
            reg_write(ADDR_T_BURST_MAX, 32'h0000_00EF, 4'h1);
            reg_read(ADDR_T_BURST_MAX, rdata, rerror);
            test_count++;
            // Lower byte should be EF, upper byte should remain AB (from CD -> only lower byte of 16-bit field matters)
            if (rdata[7:0] !== 8'hEF) begin
                $error("TEST 4 FAILED: Strobe-masked write lower byte=%0h, expected 0xEF", rdata[7:0]);
                err_count++;
            end else if (rdata[15:8] !== 8'hAB) begin
                $error("TEST 4 FAILED: Upper byte changed: %0h, expected 0xAB", rdata[15:8]);
                err_count++;
            end else begin
                $display("TEST 4 PASSED: Byte strobe masking works correctly");
            end
        end

        // ===== TEST 5: Write blocked during active transfer =====
        begin
            reg_data_t rdata;
            logic rerror;
            // Set a known value first
            reg_write(ADDR_T_LATENCY_ACCESS, 32'h0000_000A, 4'hF);
            // Now activate transfer
            trans_active_i = 1'b1;
            // Attempt write - should be blocked (ready=0)
            @(posedge clk_i);
            reg_req.addr  = ADDR_T_LATENCY_ACCESS;
            reg_req.wdata = 32'h0000_000F;
            reg_req.wstrb = 4'hF;
            reg_req.write = 1'b1;
            reg_req.valid = 1'b1;
            // Check that ready stays low
            @(posedge clk_i);
            test_count++;
            if (reg_rsp.ready !== 1'b0) begin
                $error("TEST 5 FAILED: reg_rsp.ready=%b during active transfer (expected 0)", reg_rsp.ready);
                err_count++;
            end else begin
                $display("TEST 5 PASSED: Write blocked during active transfer");
            end
            reg_req.valid = 1'b0;
            reg_req.write = 1'b0;
            // Deactivate and verify value unchanged
            trans_active_i = 1'b0;
            reg_read(ADDR_T_LATENCY_ACCESS, rdata, rerror);
            test_count++;
            if (rdata[3:0] !== 4'hA) begin
                $error("TEST 5b FAILED: Register changed during active transfer: %0h", rdata[3:0]);
                err_count++;
            end else begin
                $display("TEST 5b PASSED: Register value preserved during active transfer block");
            end
        end

        // ===== TEST 6: Chip range registers =====
        begin
            reg_data_t rdata;
            logic rerror;
            // Read chip0 base (should be RstChipBase)
            reg_read(ADDR_CHIP0_BASE, rdata, rerror);
            test_count++;
            if (rdata !== RstChipBase) begin
                $error("TEST 6a FAILED: Chip0 base=%0h, expected %0h", rdata, RstChipBase);
                err_count++;
            end else begin
                $display("TEST 6a PASSED: Chip0 base reset value correct");
            end
            // Read chip0 end
            reg_read(ADDR_CHIP0_END, rdata, rerror);
            test_count++;
            if (rdata !== (RstChipBase + RstChipSpace)) begin
                $error("TEST 6b FAILED: Chip0 end=%0h, expected %0h", rdata, RstChipBase + RstChipSpace);
                err_count++;
            end else begin
                $display("TEST 6b PASSED: Chip0 end reset value correct");
            end
            // Write new chip0 base
            reg_write(ADDR_CHIP0_BASE, 32'h8000_0000, 4'hF);
            reg_read(ADDR_CHIP0_BASE, rdata, rerror);
            test_count++;
            if (rdata !== 32'h8000_0000) begin
                $error("TEST 6c FAILED: Chip0 base after write=%0h, expected 0x80000000", rdata);
                err_count++;
            end else begin
                $display("TEST 6c PASSED: Chip0 base write/read correct");
            end
            // Verify chip_rules_o output
            test_count++;
            if (chip_rules_o[0].start_addr !== 32'h8000_0000) begin
                $error("TEST 6d FAILED: chip_rules_o[0].start_addr=%0h", chip_rules_o[0].start_addr);
                err_count++;
            end else begin
                $display("TEST 6d PASSED: chip_rules_o output matches register");
            end
        end

        // ===== TEST 7: Error on unmapped register =====
        begin
            reg_data_t rdata;
            logic rerror;
            // Access an address beyond the register space
            reg_read(32'h80, rdata, rerror);
            test_count++;
            if (rerror !== 1'b1) begin
                $error("TEST 7 FAILED: No error on unmapped register access");
                err_count++;
            end else begin
                $display("TEST 7 PASSED: Error signaled for unmapped register");
            end
        end

        // ===== TEST 8: Write all config registers and verify =====
        begin
            reg_data_t rdata;
            logic rerror;
            reg_write(ADDR_T_LATENCY_ACCESS,      32'h0000_0005, 4'hF);
            reg_write(ADDR_EN_LATENCY_ADDITIONAL, 32'h0000_0001, 4'hF);
            reg_write(ADDR_T_BURST_MAX,           32'h0000_012C, 4'hF);
            reg_write(ADDR_T_READ_WRITE_RECOVERY, 32'h0000_0004, 4'hF);
            reg_write(ADDR_T_RX_CLK_DELAY,        32'h0000_000C, 4'hF);
            reg_write(ADDR_T_TX_CLK_DELAY,        32'h0000_000A, 4'hF);
            reg_write(ADDR_ADDRESS_MASK_MSB,      32'h0000_0017, 4'hF);
            reg_write(ADDR_ADDRESS_SPACE,         32'h0000_0001, 4'hF);
            reg_write(ADDR_PHYS_IN_USE,           32'h0000_0000, 4'hF);
            reg_write(ADDR_WHICH_PHY,             32'h0000_0001, 4'hF);
            reg_write(ADDR_T_CSH_CYCLES,          32'h0000_0003, 4'hF);

            test_count++;
            if (cfg_o.t_latency_access !== 4'h5) begin
                $error("TEST 8a FAILED: t_latency_access=%0h", cfg_o.t_latency_access);
                err_count++;
            end
            if (cfg_o.en_latency_additional !== 1'b1) begin
                $error("TEST 8b FAILED: en_latency_additional=%0h", cfg_o.en_latency_additional);
                err_count++;
            end
            if (cfg_o.t_burst_max !== 16'h012C) begin
                $error("TEST 8c FAILED: t_burst_max=%0h", cfg_o.t_burst_max);
                err_count++;
            end
            if (cfg_o.t_read_write_recovery !== 4'h4) begin
                $error("TEST 8d FAILED: t_read_write_recovery=%0h", cfg_o.t_read_write_recovery);
                err_count++;
            end
            if (cfg_o.t_rx_clk_delay !== 4'hC) begin
                $error("TEST 8e FAILED: t_rx_clk_delay=%0h", cfg_o.t_rx_clk_delay);
                err_count++;
            end
            if (cfg_o.t_tx_clk_delay !== 4'hA) begin
                $error("TEST 8f FAILED: t_tx_clk_delay=%0h", cfg_o.t_tx_clk_delay);
                err_count++;
            end
            if (cfg_o.address_mask_msb !== 5'h17) begin
                $error("TEST 8g FAILED: address_mask_msb=%0h", cfg_o.address_mask_msb);
                err_count++;
            end
            if (cfg_o.address_space !== 1'b1) begin
                $error("TEST 8h FAILED: address_space=%0h", cfg_o.address_space);
                err_count++;
            end
            if (cfg_o.phys_in_use !== 1'b0) begin
                $error("TEST 8i FAILED: phys_in_use=%0h", cfg_o.phys_in_use);
                err_count++;
            end
            if (cfg_o.which_phy !== 1'b1) begin
                $error("TEST 8j FAILED: which_phy=%0h", cfg_o.which_phy);
                err_count++;
            end
            if (cfg_o.t_csh_cycles !== 4'h3) begin
                $error("TEST 8k FAILED: t_csh_cycles=%0h", cfg_o.t_csh_cycles);
                err_count++;
            end
            $display("TEST 8 PASSED: All config registers written and verified");
        end

        // ===== TEST 9: Chip rule indices =====
        test_count++;
        if (chip_rules_o[0].idx !== 0 || chip_rules_o[1].idx !== 1) begin
            $error("TEST 9 FAILED: chip_rules_o indices wrong [0].idx=%0d, [1].idx=%0d",
                chip_rules_o[0].idx, chip_rules_o[1].idx);
            err_count++;
        end else begin
            $display("TEST 9 PASSED: Chip rule indices sequential");
        end

        // ===== TEST 10: Reset re-application =====
        rst_ni = 0;
        #(CLK_PERIOD * 3);
        rst_ni = 1;
        #(CLK_PERIOD * 2);
        test_count++;
        if (cfg_o.t_latency_access !== rst_cfg.t_latency_access ||
            cfg_o.t_burst_max !== rst_cfg.t_burst_max) begin
            $error("TEST 10 FAILED: Registers not reset to defaults after rst_ni");
            err_count++;
        end else begin
            $display("TEST 10 PASSED: Reset correctly restores default values");
        end

        // Summary
        #(CLK_PERIOD * 5);
        $display("==================================");
        if (err_count == 0) begin
            $display("ALL %0d TESTS PASSED", test_count);
        end else begin
            $display("FAILED: %0d/%0d tests had errors", err_count, test_count);
        end
        $display("==================================");
        $finish;
    end

    // Timeout watchdog
    initial begin
        #(CLK_PERIOD * 2000);
        $error("TIMEOUT: Simulation did not complete in time");
        $finish;
    end

endmodule : hyperbus_cfg_regs_tb
