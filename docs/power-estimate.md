# Power estimate

This page shows how the power figures in the README are obtained. They are
pre-layout estimates, not silicon measurements.

- Tool: OpenSTA `report_power`, with switching activity from a Verilator VCD
- Technology: IHP SG13G2, 130 nm, fast corner (Vmax, Tmin)
- No UPF is used here: the savings are calculated from the per-block results

## Per-block results, no power saving

| Block | Internal (µW) | Switching (µW) | Leakage (µW) |
|-------|--------------:|---------------:|-------------:|
| `gen_sram_bank*` | 10533.4 | ~0 | 0.463 |
| `i_core_wrap` | 5307.555 | 6.94 | 5.53 |
| `i_dm_top` | 3542.297 | 0.855 | 1.86 |
| `i_uart` | 2767.772 | 73.4 | 1.17 |
| `i_dmi_jtag` | 2653.397 | 373.761 | 0.918 |
| `i_gpio` | 1783.56 | 0 | 0.666 |
| `i_timer` | 1425.08 | 2.42 | 0.829 |
| `i_main_xbar` | 493.076 | 7 | 2.9 |
| `i_soc_ctrl` | 384.48 | ~0 | 0.175 |
| `i_power` | 88.5 | 0 | 0.0227 |
| `i_obi_demux` | 26.7 | ~0 | 0.264 |
| `i_addr_decode_periphs` | 0 | ~0 | 0.426 |

SoC total: **29.5 mW**. Core (`i_core_wrap`) total reported by the tool:
**5.34 mW**.

## Calculation

In both sleep modes the clocks of the core and of the SRAM are gated. Power
gating also switches off the core. In v1.1.0 only the core clock was gated.

| Mode | Core | SoC |
|------|------|-----|
| Active | 5.34 mW | 29.5 mW |
| Clock gating | leakage only = 5.53 µW | 29.5 mW − core internal − core switching − SRAM internal = 13.7 mW |
| Power gating | 1924 × 0.747 nW = 1.44 µW | 29.5 mW − core total + 1.44 µW − SRAM internal = 13.6 mW |

1924 is the number of core flip-flops and 0.747 nW the leakage assumed for each
retention flip-flop.

## Limits

- The leakage of the power switches and isolation cells is not included.
- The retention leakage is an assumed value per flip-flop, not the result of
  characterised retention cells.
- The SRAM internal power is assumed to come from its clock. It should be
  checked with an activity file taken while the SRAM clock is gated.
- There is no clock tree or routing at this point of the flow.

## Target architecture (not implemented)

The figures above describe the design in this repository. The table below is an
estimate for a possible next version, calculated from the same per-block data.
None of it is implemented or verified.

Assumptions:

- Clock gating: the clocks of all blocks except the timer and the PMU are gated.
- Power gating: all blocks except the timer, the PMU and the SRAM are switched
  off. The SRAM stays powered without a clock, to keep the program and data.
- In power gating, the timer and the PMU run from a clock divided by 1000
  (50 MHz to 50 kHz), so their internal and switching power drop by 1000.

| Mode | Calculation | SoC | Reduction |
|------|-------------|-----|-----------|
| Active | — | 29.5 mW | — |
| Clock gating | timer + PMU (internal + switching) + leakage of all blocks | 1.53 mW | ~94.8 % |
| Power gating | (timer + PMU) / 1000 + their leakage + SRAM leakage + core retention (1.44 µW) | 4.27 µW | ~99.99 % |

Reaching these figures would need, at least: the peripherals, interconnect and
debug module in the switchable domain (UPF and RTL), a clock divider for the
timer and the PMU, `sleep_ms()` adapted to the slower clock, and a wakeup path
for the blocks that are switched off. The power switches and isolation cells are
not included either.

The v1.0.0 table used these two values with an active power of 2.95 mW instead
of 29.5 mW, which gave 48 % and 99.86 %.

## Correction

Version 1.0.0 reported 2.95 mW, 1.53 mW and 4.27 µW (48 % and 99.86 %). The
active power was wrong by a factor of ten (29.5 mW). The other two values assumed
that almost the whole SoC was gated and that the clock was divided by 1000 in
deep sleep, which this design does not do.
