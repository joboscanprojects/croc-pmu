// Copyright 2026 Polytechnic University of Valencia.
// SPDX-License-Identifier: Apache-2.0
//
// Authors:
// - Jose Daniel Boscá Candel <josedaniel@joboscan.es>

// Writes a pattern into the SRAM, sleeps with the SRAM clock gated (clock gating,
// then clock and power gating) and checks that the pattern is still there.
// pmu_monitor.sv checks that the SRAM clock was really stopped.

#include "uart.h"
#include "print.h"
#include "timer.h"
#include "power.h"

#define N 256
static volatile unsigned int buf[N];

static unsigned int pattern(unsigned int i, unsigned int round) {
    return (i * 0x9E3779B9u) ^ (round * 0x5A5A5A5Au) ^ (unsigned int)&buf[i];
}

static int check(unsigned int round) {
    int bad = 0;
    for (unsigned int i = 0; i < N; i++)
        if (buf[i] != pattern(i, round)) bad++;
    return bad;
}

int main() {
    const unsigned int mode[2] = {POWER_SLEEP, POWER_DEEP_SLEEP};
    int bad = 0;
    uart_init();
    for (unsigned int r = 0; r < 2; r++) {
        for (unsigned int i = 0; i < N; i++) buf[i] = pattern(i, r);
        power_set_mode(mode[r]);
        sleep_ms(4);
        power_set_mode(POWER_LIGHT_SLEEP);
        bad += check(r);
    }
    printf("sram_retention: %x words wrong\n", bad);
    uart_write_flush();
    return bad == 0 ? 1 : 0;
}
