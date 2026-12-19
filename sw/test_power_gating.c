// Copyright 2026 Polytechnic University of Valencia.
// SPDX-License-Identifier: Apache-2.0
//
// Authors:
// - Jose Daniel Boscá Candel <josedaniel@joboscan.es>

// clock and power gating during WFI. The pass/fail decision is made by verif/pmu_monitor.sv,
// which looks at the hardware signals, and not by this program.

#include "uart.h"
#include "print.h"
#include "timer.h"
#include "power.h"

int main() {
    uart_init();
    printf("power_gating: sleep\n");
    uart_write_flush();

    power_set_mode(POWER_DEEP_SLEEP);
    sleep_ms(4);
    power_set_mode(POWER_LIGHT_SLEEP);

    printf("power_gating: awake\n");
    uart_write_flush();
    return 1;
}
