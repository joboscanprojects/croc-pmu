# Power Management Module

This folder contains the hardware implementation of the power management system for the CROC chip. The module provides clock gating and power domain control capabilities.

## File Descriptions

### `power.sv`
Software interface of the power management unit:
- Instantiates the OBI register block
- Converts the selected mode into the target state for the policy unit (`sw_target_state_o`)
- Requests clock gating (`clk_gate_en_o`) when the core is idle

### `power_policy_unit.sv`
FSM that waits for the core to be idle, requests power-down and requests power-up on a wakeup event.

### `core_power_controller.sv`
FSM that sequences clock enable, isolation, retention, reset and power switch.

### `power_types.sv`
Shared power state type (`pd_state_e`).

### `power_reg_pkg.sv`
Register package that defines the register structure and interface:
- Defines the `power_reg2hw_t` struct for register-to-hardware signals
- Contains register offset definitions (e.g., `POWER_MODE_OFFSET`)
- Specifies address width (12 bits = 4 KB address space)
- Defines the power mode register with 2-bit width for mode selection

### `power_reg_top.sv`
Register interface module that handles OBI protocol communication:
- Implements an OBI slave interface for register access
- Manages read/write transactions to power control registers
- Implements the power mode register (2-bit value controlling the power state)
- Provides pipelining for OBI requests/responses
- Always grants OBI requests and handles address decoding

### `icg_box.sv`
Integrated Clock Gating (ICG) cell implementation:
- Creates a latched clock signal to gate the main clock
- Takes enable signal (E), main clock (CLK), and test enable (TE) as inputs
- Outputs a gated clock (GCLK) that reduces dynamic power consumption
- Uses a latch-based approach for zero-overhead clock gating

Isolation cells are not instantiated in the RTL; they are inferred from `constraints/croc.upf`.

## Usage

The power management module interfaces with the system through:
- **OBI Interface**: Register access for power mode control
- **Control Inputs**: Core busy signal for sleep decision making
- **Control Outputs**: Clock gating enable and target power state
