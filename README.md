# croc-pmu — Power Management Unit for RISC-V Croc SoC

[![License](https://img.shields.io/badge/License-Apache_2.0_%7C_SHL_0.51-blue.svg)](#license)
[![Platform](https://img.shields.io/badge/Platform-PULP_Croc_SoC-orange)](https://github.com/pulp-platform/croc)
[![ISA](https://img.shields.io/badge/ISA-RISC--V_RV32IMC-green)](https://riscv.org)
[![EDA](https://img.shields.io/badge/EDA-OpenROAD_|_Yosys_|_OpenSTA-purple)](https://openroad.readthedocs.io)
[![UPF simulation](https://img.shields.io/badge/UPF_simulation-180nm-red)](#technology)
[![Power estimate](https://img.shields.io/badge/Power_estimate-IHP_SG13G2_130nm-red)](#technology)

A modular, open-source **Power Management Unit (PMU)** integrated into the
[PULP Croc SoC](https://github.com/pulp-platform/croc) — an open-source
RISC-V SoC based on the CVE2 (Ibex) core. Implements **clock gating** and
**power gating**, with the power intent described in UPF (IEEE 1801).

> Developed as part of the thesis *"Power Management Unit for RISC-V SoC"*
> at Universitat Politècnica de València (UPV), within the EU PERTE Chip-funded
> NANO Chair programme. April 2026.

---

## Technology

Two technologies are used, for different purposes:

| Step | Tool | Technology |
|------|------|------------|
| Power-aware (UPF) simulation | Cadence Xcelium | Proprietary 180 nm PDK (not included) |
| Power estimate | Yosys, OpenROAD / OpenSTA | IHP SG13G2, 130 nm (open PDK) |

The 180 nm PDK is proprietary. This repository contains no data from it:
technology mapping commands are left out of `constraints/croc.upf`. The power
figures below come from the IHP flow (`openroad/scripts/chip.tcl`) and do not
apply to the 180 nm technology.

---

## Key Results

Pre-layout power estimate with **OpenSTA** (`report_power`), IHP SG13G2 130 nm,
fast corner (Vmax, Tmin). In both sleep modes the clock of the CPU core and of
the SRAM is gated; power gating also switches off the core.

| Mode                        | CPU core | Core reduction | SoC     | SoC reduction |
|-----------------------------|----------|----------------|---------|---------------|
| Active                      | 5.34 mW  | —              | 29.5 mW | —             |
| Clock Gating                | 5.53 µW  | **99.90 %**    | 13.7 mW | **~54 %**     |
| Clock Gating + Power Gating | 1.44 µW  | **99.97 %**    | 13.6 mW | **~54 %**     |

The SRAM keeps its contents without a clock (checked by `test_sram_retention`).
The rest of the SoC (debug, UART, GPIO, timer, interconnect) stays powered and
clocked. The SoC figures assume that the SRAM power in the report is due to its
clock; this has not been checked with a new activity file. Power
switch and isolation cell leakage is not included. See
[docs/power-estimate.md](docs/power-estimate.md) for the data and the calculation.

A possible next version, with the rest of the SoC gated and a slower clock for
the timer and the PMU in power gating, is estimated at ~99.99 %. It is not
implemented: see [Target architecture](docs/power-estimate.md#target-architecture-not-implemented).

> These figures replace the ones published in v1.0.0 (48 % and 99.86 %), which
> were wrong. In v1.1.0 only the core clock was gated (~18 % at SoC level).

---

## Architecture Overview

The PMU is integrated as a **memory-mapped peripheral** in `croc_domain.sv`,
connected to the system via the OBI bus through the OBI Demux.

```
┌──────────────────────────────────────────────────────┐
│                  Power Management Unit               │
│                                                      │
│   ┌─────────────────────┐                            │
│   │   SW/HW Firmware    │  power.sv / power.c        │
│   │  (OBI registers)    │  power_reg_pkg.sv          │
│   └──────────┬──────────┘                            │
│              │ sw_target_state / core_idle / wakeup  │
│   ┌──────────▼──────────┐                            │
│   │  Power Policy Unit  │  power_policy_unit.sv      │
│   │       (PPU)         │  → decides which mode      │
│   └──────────┬──────────┘                            │
│              │ pwr_req_valid / target_state          │
│   ┌──────────▼──────────┐                            │
│   │ Power Domain Control│  core_power_controller.sv  │
│   │       (PDC)         │  → drives physical signals │
│   └──────────┬──────────┘                            │
│              │ clock_en / isolate / retention /      │
│              │ reset_n / switch_en                   │
│   ┌──────────▼──────────┐                            │
│   │  UPF / Physical     │  croc.upf (IEEE 1801)      │
│   │  Implementation     │  → ICG cells, isolation,   │
│   └──────────┬──────────┘    retention registers     │
│              │                                       │
│              ▼                                       │
│          CPU (Ibex)                                  │
└──────────────────────────────────────────────────────┘
```

### Power Domains

| Domain       | Type              | Contents                                    |
|--------------|-------------------|---------------------------------------------|
| `PD_AON`     | Always-On         | Everything except the core: PMU, Timer, SRAM, GPIO, UART, OBI Crossbar/Demux, DM/JTAG, SOC CTRL |
| `PD_CPU`     | Switchable        | Core (`i_core_wrap`)                        |

### Operating Modes

| Mode              | SW Call                        | Clock  | Power Domain | Wakeup Latency |
|-------------------|--------------------------------|--------|--------------|----------------|
| Active (WFI)      | `power_set_mode(POWER_LIGHT_SLEEP)` | ON     | ON           | ~0 cycles      |
| Clock Gating      | `power_set_mode(POWER_SLEEP)` | GATED  | ON           | Low            |
| Power Gating      | `power_set_mode(POWER_DEEP_SLEEP)` | GATED  | OFF          | High           |

---

## RTL Components

| File                        | Description                                              |
|-----------------------------|----------------------------------------------------------|
| `rtl/croc_domain.sv`        | Croc domain with the PMU integrated (modified from Croc) |
| `rtl/croc_pkg.sv`           | Croc address map with the PMU added (modified from Croc) |
| `rtl/power/power.sv`        | Software interface — OBI register and clock gating request |
| `rtl/power/power_reg_pkg.sv` | Register definitions                                    |
| `rtl/power/power_reg_top.sv` | OBI register block                                      |
| `rtl/power/power_policy_unit.sv` | PPU — power mode decision engine (FSM)              |
| `rtl/power/core_power_controller.sv` | PDC — drives clock/isolation/retention/reset/switch signals |
| `rtl/power/power_types.sv`  | Shared types and enumerations                            |
| `constraints/croc.upf`      | UPF file — power domains, supply nets, isolation rules   |
| `verif/pmu_monitor.sv`      | Simulation monitor — checks the sequence and the gated time |
| `sw/lib/inc/power.h`        | Firmware header — mode definitions and API               |
| `sw/lib/src/power.c`        | Firmware driver — power_set_mode()                       |
| `sw/test_*.c`               | One test program per power mode                          |
| `Bender.yml`                | Source manifest (modified from Croc)                     |

---

## PPU ↔ PDC Handshake Protocol

The PPU and PDC communicate via a synchronous handshake:

```
PPU → PDC:   pwr_req_valid  (request to change power state)
             target_state   (desired power domain state)

PDC → PPU:   pwr_ack        (transition complete)
             current_state  (actual power domain state)
```

Power gating sequence (entry):
```
1. PPU asserts pwr_req_valid + target_state = DEEP_SLEEP
2. PDC gates the clock (clock_en = 0)
3. PDC asserts isolate → isolates PD_CPU outputs
4. PDC asserts retention → saves registers to always-on retention cells
5. PDC asserts the domain reset (reset_n = 0)
6. PDC de-asserts switch_en → cuts power to PD_CPU
7. PDC asserts pwr_ack
```

Power gating sequence (exit / wakeup):
```
1. Wakeup interrupt received (always-on domain)
2. PDC asserts switch_en → restores power to PD_CPU
3. PDC releases the domain reset (reset_n = 1)
4. PDC de-asserts retention → restores register state
5. PDC de-asserts isolate → re-enables PD_CPU outputs
6. PDC restores clock (clock_en = 1)
7. Core receives the held interrupt and resumes after the WFI instruction
```

The domain reset (`core_pg_rst_n`) is generated but not connected to the core in
`croc_domain.sv`: the core state is restored by the retention registers.

---

## Verification

Three independent verification flows were used:

```
Software Tests & RTL
        │
        ├──► Verilator Simulation (no UPF) ──► GTKWave signal analysis
        │
        ├──► Xcelium Simulation  (with UPF) ──► GTKWave signal analysis
        │                                        (isolation/retention/switch)
        │
        └──► Yosys Synthesis ──► OpenSTA Power Analysis
```

### RTL tests (Verilator, no UPF)

Run with `make sim`. The result is decided by `verif/pmu_monitor.sv`, which
observes the clock gate, isolation, retention and switch signals in the SoC.
Without UPF, Verilator checks the control signals but not the loss and
restoration of state.

| Test | Mode | Result |
|------|------|--------|
| `test_active` | WFI (no clock gating) — `POWER_LIGHT_SLEEP` | ✅ PASS |
| `test_clock_gating` | Clock Gating — `POWER_SLEEP` | ✅ PASS |
| `test_power_gating` | Clock Gating + Power Gating — `POWER_DEEP_SLEEP` | ✅ PASS |
| `test_sram_retention` | SRAM pattern kept across `POWER_SLEEP` and `POWER_DEEP_SLEEP` | ✅ PASS |

### Power-aware tests (Xcelium, UPF, 180 nm)

The Xcelium setup is not included in this repository. These simulations were run
on the v1.0.0 RTL and have not been repeated since the wakeup fixes.

| Test | Scope | Result |
|------|-------|--------|
| UPF sequence | Isolation → retention → switch → wakeup | ✅ PASS |
| Wake-up | Register restore → clock restore → execution resume | ✅ PASS |

---

## Getting Started

### Prerequisites

```bash
# RTL simulation (no UPF)
verilator --version   # tested with 5.020
bender --version      # tested with 0.28.2
riscv64-unknown-elf-gcc --version

# UPF-aware simulation
xcelium -version      # Cadence Xcelium (license required)

# Synthesis + power analysis
yosys --version       # >= 0.36
openroad -version     # >= 3.0
opensta               # included with OpenROAD
```

### Clone, Setup and Simulate

This repository contains only the files that differ from Croc. `make setup`
downloads the matching Croc version (commit `9f3e3ac`) into `build/croc` and
copies the PMU files on top.

```bash
git clone https://github.com/joboscanprojects/croc-pmu.git
cd croc-pmu
make sim      # runs setup, builds the SoC and runs the four tests
```


---

## Integration into Croc SoC

The PMU is a memory-mapped peripheral on the OBI bus, at `0x0300_C000`. The full
integration is in `rtl/croc_domain.sv`:

```systemverilog
// OBI register and clock gating request
power                 i_power                 ( /* ... */ );
// Decides when to switch the core domain off and on
power_policy_unit     i_power_policy_unit     ( /* ... */ );
// Sequences clock, isolation, retention, reset and switch
core_power_controller i_core_power_controller ( /* ... */ );
// Gates the core clock
tc_clk_gating         i_core_clk_gate         ( /* ... */ );
```

---

## Firmware API

```c
#include "power.h"

// Set power mode
power_set_mode(POWER_LIGHT_SLEEP);  // WFI only
power_set_mode(POWER_SLEEP);        // Clock gating
power_set_mode(POWER_DEEP_SLEEP);   // Clock + power gating

// Timed sleep (wakeup via timer interrupt)
sleep_ms(10);
```

---

## License

Each source file states its license in the `SPDX-License-Identifier` line:

- **Apache License 2.0** — PMU RTL (`rtl/power/`), power intent, simulation
  monitor and software. See [LICENSES/Apache-2.0.txt](LICENSES/Apache-2.0.txt).
- **Solderpad Hardware License 0.51** — files modified from Croc:
  `rtl/croc_domain.sv`, `rtl/croc_pkg.sv`, `Bender.yml` and
  `openroad/scripts/chip.tcl`. See [LICENSE.md](LICENSE.md).

[Croc](https://github.com/pulp-platform/croc) is developed by ETH Zurich and the
University of Bologna (PULP Platform). `make setup` downloads it from its own
repository, under its own licenses.

This repository contains no proprietary PDK data.

---

## Author

**José Daniel Boscá Candel**
RISC-V SoC IP Designer & Embedded Linux Consultant
Valencia, Spain · Available for remote consulting

- GitHub: [@joboscanprojects](https://github.com/joboscanprojects)
- LinkedIn: [linkedin.com/jobs](https://www.linkedin.com/in/jose-daniel-bosc%C3%A1-candel-6438ab3a9/)
- Email: josedaniel@joboscan.es

*Open to consulting contracts, IP licensing, and research collaboration
in RISC-V SoC design, low-power IP, and embedded Linux.*