# PMU Architecture

## System Context

The PMU is integrated as a memory-mapped peripheral inside `croc_domain.sv`,
connected to the OBI bus through the OBI Demux alongside GPIO, UART, Timer,
and SoC registers.

```
croc_soc
└── croc_domain
    ├── JTAG / Debug
    ├── CVE2 (Ibex) core
    ├── OBI Crossbar
    ├── OBI Demux
    │   ├── SoC Regs
    │   ├── GPIO
    │   ├── UART
    │   ├── Timer
    │   ├── PMU  ◄─────────────── this module
    │   └── Mem Banks
    └── user_domain
```

---

## Internal Architecture

```
                     ┌────────────────────────────────────┐
                     │       Power Management Unit        │
                     │                                    │
  OBI bus ──────────►│  ┌──────────────────────────────┐  │
  (memory-mapped)    │  │      SW/HW Firmware          │  │
                     │  │                              │  │
                     │  │  power.sv         power.c    │  │
                     │  │  power_reg_pkg.sv power.h    │  │
                     │  │  power_reg_top.sv            │  │
                     │  └──────────────┬───────────────┘  │
                     │                 │                  │
                     │   sw_target_state[1:0]             │
                     │   core_idle_i                      │
                     │   wakeup_i                         │
                     │                 │                  │
                     │  ┌──────────────▼───────────────┐  │
                     │  │    Power Policy Unit (PPU)   │  │
                     │  │                              │  │
                     │  │  power_policy_unit.sv        │  │
                     │  │  power_types.sv              │  │
                     │  │                              │  │
                     │  │  · Monitors core_idle        │  │
                     │  │  · Monitors sw_target_state  │  │
                     │  │  · Decides operating mode    │  │
                     │  │  · Issues power request      │  │
                     │  └──────────────┬───────────────┘  │
                     │                 │                  │
                     │   ◄──── Handshake Protocol ────►   │
                     │   pwr_req_valid    pwr_ack         │
                     │   target_state     current_state   │
                     │                 │                  │
                     │  ┌──────────────▼───────────────┐  │
                     │  │  Power Domain Control (PDC)  │  │
                     │  │                              │  │
                     │  │  core_power_controller.sv    │  │
                     │  │  icg_box.sv                  │  │
                     │  │                              │  │
                     │  │  · Drives physical signals   │  │
                     │  │  · Sequences PG transitions  │  │
                     │  │  · Manages wakeup            │  │
                     │  └──────────────┬───────────────┘  │
                     │                 │                  │
                     │  ┌──────────────▼───────────────┐  │
                     │  │   UPF / Physical Layer       │  │
                     │  │                              │  │
                     │  │  croc.upf  (IEEE 1801)       │  │
                     │  │                              │  │
                     │  │  · Power domain definitions  │  │
                     │  │  · Supply net declarations   │  │
                     │  │  · Isolation cell rules      │  │
                     │  │  · Retention register rules  │  │
                     │  │  · Power switch rules        │  │
                     │  └──────────────┬───────────────┘  │
                     └─────────────────┼──────────────────┘
                                       │
                                       ▼
                              ┌─────────────────┐
                              │   CPU (Ibex)    │
                              │  PD_CPU domain  │
                              └─────────────────┘
```

---

## Power Domains

### PD_AON — Always-On Domain

Never powered down. Contains elements that must remain active
during deep sleep to detect wakeup events.

| Element  | Reason                                      |
|----------|---------------------------------------------|
| PMU      | Must stay alive to restore the power        |
| Timer, GPIO, UART | Sources of wakeup interrupts       |
| SRAM     | Retains data across power gating transitions|
| OBI Crossbar/Demux, DM/JTAG, SOC CTRL | Not gated in this version |

### PD_CPU — Switchable Domain

Powered down during `POWER_DEEP_SLEEP` mode. It contains only the CPU core
(`i_croc/i_core_wrap`). Its registers are saved to retention cells before power
is cut, and the signals towards `PD_AON` are isolated and hold their last value.

---

## PPU — Power Policy Unit FSM

The PPU implements a finite state machine that monitors system
conditions and decides when to request power mode transitions.

```
                    ┌─────────────────┐
          reset ───►│     ACTIVE      │◄─── wakeup
                    │  (clk running)  │
                    └────────┬────────┘
                             │ core_idle & sw_target = SLEEP
                             ▼
                    ┌─────────────────┐
                    │  CLOCK_GATING   │
                    │  (clk gated)    │
                    └────────┬────────┘
                             │ sw_target = DEEP_SLEEP
                             ▼
                    ┌─────────────────┐
                    │  POWER_GATING   │
                    │  (domain off)   │
                    └─────────────────┘
```

### PPU Input Signals

| Signal             | Source    | Description                          |
|--------------------|-----------|--------------------------------------|
| `sw_target_state`  | Firmware  | Software-requested power mode        |
| `core_idle_i`      | CVE2 core | Core is idle (WFI executed)          |
| `wakeup_i`         | Timer/IRQ | Wakeup event detected                |
| `pwr_ack`          | PDC       | Previous transition completed        |

### PPU Output Signals

| Signal          | Destination | Description                       |
|-----------------|-------------|-----------------------------------|
| `pwr_req_valid` | PDC         | New power state requested         |
| `target_state`  | PDC         | Target power domain state         |

---

## PDC — Power Domain Control Sequencer

The PDC implements the safe power-on and power-off sequences,
ensuring all UPF rules are respected. Incorrect sequencing
(e.g. cutting power before asserting isolation) can cause
metastability or data corruption.

### Power-Off Sequence (entry into DEEP_SLEEP)

```
Step 1: clock_en = 0         → stop the clock of PD_CPU
Step 2: assert isolate       → hold PD_CPU outputs at their last value
Step 3: assert retention     → save CPU registers to AON supply
Step 4: assert reset         → reset_n = 0 (not connected to the core)
Step 5: de-assert switch_en  → cut VDD to PD_CPU
Step 6: assert pwr_ack       → notify PPU: transition complete
```

### Power-On Sequence (wakeup from DEEP_SLEEP)

```
Step 1: assert switch_en     → restore VDD to PD_CPU
Step 2: release reset        → reset_n = 1 (not connected to the core)
Step 3: de-assert retention  → restore CPU registers from AON
Step 4: de-assert isolate    → reconnect PD_CPU outputs
Step 5: clock_en = 1         → restart the clock of PD_CPU
Step 6: assert pwr_ack       → notify PPU: wakeup complete
        CPU receives the held interrupt and resumes after WFI
```
