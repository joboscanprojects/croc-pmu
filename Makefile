# Copyright 2026 Polytechnic University of Valencia.
# SPDX-License-Identifier: Apache-2.0
#
# Authors:
# - Jose Daniel Boscá Candel <josedaniel@joboscan.es>

# This repository holds only the files that differ from Croc. `make setup`
# downloads the matching Croc version and copies them on top.

CROC_URL    ?= https://github.com/pulp-platform/croc.git
CROC_COMMIT ?= 9f3e3ac9d0251305ad69df2fdbcd1672ca99acd9
CROC_DIR    ?= build/croc

BENDER       ?= bender
VERILATOR    ?= verilator
RISCV_PREFIX ?= riscv64-unknown-elf-

TESTS  := active clock_gating power_gating sram_retention
VFLAGS := --binary --timing -j 0 -O3 -MAKEFLAGS OPT_FAST=-O1 -Wno-fatal -Wno-style -Wno-BLKANDNBLK \
          -Wno-WIDTHEXPAND -Wno-WIDTHTRUNC -Wno-WIDTHCONCAT -Wno-ASCRANGE \
          --unroll-count 16 --x-assign fast --x-initial fast

# Set TRACE=--trace-fst to write build/croc/verilator/croc.fst
TRACE  ?=

OVERLAY := Bender.yml rtl sw verif openroad

.PHONY: help setup sw build sim clean

help:
	@echo "make setup  download Croc and add the PMU files"
	@echo "make sim    build and run the three power mode tests with Verilator"
	@echo "make clean  remove build/"

$(CROC_DIR)/.git:
	git clone $(CROC_URL) $(CROC_DIR)
	git -C $(CROC_DIR) checkout -q $(CROC_COMMIT)

setup: $(CROC_DIR)/.git
	cp -Rp $(OVERLAY) $(CROC_DIR)/

sw: setup
	$(MAKE) -C $(CROC_DIR)/sw RISCV_PREFIX=$(RISCV_PREFIX) \
	  RISCV_LDFLAGS='-static -nostartfiles -lgcc $$(RISCV_FLAGS)' compile

build: setup
	cd $(CROC_DIR) && $(BENDER) script verilator -t rtl -t verilator -DSYNTHESIS -DVERILATOR > verilator/croc.f
	cd $(CROC_DIR)/verilator && $(VERILATOR) $(VFLAGS) $(TRACE) --top tb_croc_soc -f croc.f

sim: build sw
	@mkdir -p build/logs; fail=0; \
	for t in $(TESTS); do \
	  (cd $(CROC_DIR)/verilator && ./obj_dir/Vtb_croc_soc +binary=../sw/bin/test_$$t.hex +pmu_expect=$$t) \
	    > build/logs/$$t.log 2>&1; \
	  grep -q "return code 0x1$$" build/logs/$$t.log || { echo "$$t: wrong return code"; fail=1; }; \
	  grep "^\[PMU\]" build/logs/$$t.log; \
	  grep -q "^\[PMU\] $$t: PASS" build/logs/$$t.log || fail=1; \
	done; exit $$fail

clean:
	rm -rf build
