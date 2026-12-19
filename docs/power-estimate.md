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

Only the core is clock gated and power gated.

| Mode | Core | SoC |
|------|------|-----|
| Active | 5.34 mW | 29.5 mW |
| Clock gating | leakage only = 5.53 µW | 29.5 mW − core internal − core switching = 24.2 mW |
| Power gating | 1924 × 0.747 nW = 1.44 µW | 29.5 mW − core total + 1.44 µW = 24.2 mW |

1924 is the number of core flip-flops and 0.747 nW the leakage assumed for each
retention flip-flop.

## Limits

- The leakage of the power switches and isolation cells is not included.
- The retention leakage is an assumed value per flip-flop, not the result of
  characterised retention cells.
- There is no clock tree or routing at this point of the flow.

## Correction

Version 1.0.0 reported 2.95 mW, 1.53 mW and 4.27 µW (48 % and 99.86 %). The
active power was wrong by a factor of ten (29.5 mW). The other two values assumed
that almost the whole SoC was gated and that the clock was divided by 1000 in
deep sleep, which this design does not do.
