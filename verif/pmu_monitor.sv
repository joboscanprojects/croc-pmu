// Copyright 2026 Polytechnic University of Valencia.
// SPDX-License-Identifier: Apache-2.0
//
// Authors:
// - Jose Daniel Boscá Candel <josedaniel@joboscan.es>

// Simulation-only monitor, bound into croc_domain. It checks the order of the
// power control signals and counts how long the core and the SRAM were really
// gated or off. Select the expected result with
// +pmu_expect=active|clock_gating|power_gating|sram_retention.
module pmu_monitor #(
  parameter int unsigned TimeoutCycles = 1_000_000,
  // Longest time the core may stay idle once its power and clock are back
  parameter int unsigned MaxWakeCycles = 100
) (
  input logic clk_i,
  input logic rst_ni,
  input logic icg_en_i,     // enable of the core clock gate
  input logic isolate_i,
  input logic retain_i,
  input logic switch_en_i,
  input logic core_busy_i,
  input logic sram_clk_en_i  // 1 if any SRAM bank gets the clock
);

  int unsigned cycles;
  int unsigned sram_gated_cycles;
  int unsigned gated_cycles, off_cycles, off_entries, errors;
  int unsigned wake_cycles;
  logic        waking;
  logic icg_en_q, isolate_q, retain_q, switch_en_q;

  always_ff @(posedge clk_i or negedge rst_ni) begin
    if (!rst_ni) begin
      cycles       <= 0;
      gated_cycles <= 0;
      sram_gated_cycles <= 0;
      off_cycles   <= 0;
      off_entries  <= 0;
      errors       <= 0;
      wake_cycles  <= 0;
      waking       <= 1'b0;
      icg_en_q     <= 1'b1;
      isolate_q    <= 1'b0;
      retain_q     <= 1'b0;
      switch_en_q  <= 1'b1;
    end else begin
      icg_en_q    <= icg_en_i;
      isolate_q   <= isolate_i;
      retain_q    <= retain_i;
      switch_en_q <= switch_en_i;

      // The core never finished: it did not wake up
      cycles <= cycles + 1;
      if (cycles == TimeoutCycles) begin
        $display("[PMU] ERROR @%0t: timeout, the program did not finish", $time);
        $finish();
      end

      if (!icg_en_i)                   gated_cycles <= gated_cycles + 1;
      if (!sram_clk_en_i)              sram_gated_cycles <= sram_gated_cycles + 1;
      if (!switch_en_i)                off_cycles   <= off_cycles + 1;
      if (!switch_en_i && switch_en_q) off_entries  <= off_entries + 1;

      // The interrupt that restored the power must also wake up the core
      if (!switch_en_i) begin
        waking      <= 1'b1;
        wake_cycles <= 0;
      end else if (waking && icg_en_i) begin
        wake_cycles <= wake_cycles + 1;
        if (core_busy_i) begin
          waking <= 1'b0;
        end else if (wake_cycles == MaxWakeCycles) begin
          $display("[PMU] ERROR @%0t: power restored but the core is still asleep", $time);
          errors <= errors + 1;
        end
      end

      // Clock stopped before isolating
      if (isolate_i && !isolate_q && icg_en_q) begin
        $display("[PMU] ERROR @%0t: isolation asserted with the clock running", $time);
        errors <= errors + 1;
      end
      // Isolated before saving state
      if (retain_i && !retain_q && !isolate_q) begin
        $display("[PMU] ERROR @%0t: retention asserted before isolation", $time);
        errors <= errors + 1;
      end
      // Clock stopped, isolated and state saved before and while power is off
      if (!switch_en_i && (icg_en_i || !isolate_i || !retain_i ||
                           icg_en_q || !isolate_q || !retain_q)) begin
        $display("[PMU] ERROR @%0t: power off without clock off/isolation/retention", $time);
        errors <= errors + 1;
      end
      // State restored before isolation is released
      if (!isolate_i && isolate_q && retain_q) begin
        $display("[PMU] ERROR @%0t: isolation released before restore", $time);
        errors <= errors + 1;
      end
      // Isolation released before the clock restarts
      if (icg_en_i && !icg_en_q && isolate_q) begin
        $display("[PMU] ERROR @%0t: clock restarted while isolated", $time);
        errors <= errors + 1;
      end
    end
  end

  final begin
    string expected;
    bit    ok;
    $display("[PMU] gated_cycles=%0d sram_gated_cycles=%0d off_cycles=%0d off_entries=%0d errors=%0d",
             gated_cycles, sram_gated_cycles, off_cycles, off_entries, errors);
    if ($value$plusargs("pmu_expect=%s", expected)) begin
      case (expected)
        "active":         ok = gated_cycles == 0 && sram_gated_cycles == 0 && off_cycles == 0;
        "clock_gating":   ok = gated_cycles > 1000 && sram_gated_cycles > 1000 && off_cycles == 0;
        "power_gating":   ok = off_cycles > 1000 && off_entries == 1 && sram_gated_cycles > 1000;
        "sram_retention": ok = off_entries == 1 && sram_gated_cycles > 2000;
        default:        ok = 1'b0;
      endcase
      $display("[PMU] %s: %s", expected, (ok && errors == 0 && cycles < TimeoutCycles) ? "PASS" : "FAIL");
    end
  end

endmodule

bind croc_domain pmu_monitor i_pmu_monitor (
  .clk_i       ( clk_i          ),
  .rst_ni      ( rst_ni         ),
  .icg_en_i    ( core_clk_final ),
  .isolate_i   ( core_isolate   ),
  .retain_i    ( core_retain    ),
  .switch_en_i ( core_switch_en ),
  .core_busy_i ( core_busy_o    ),
  .sram_clk_en_i ( |sram_clk_en  )
);
