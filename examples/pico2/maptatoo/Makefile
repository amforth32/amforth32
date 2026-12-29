# SPDX-License-Identifier: GPL-3.0-only
# Unit test runner for the MAPTATTOO BLE gateway on ARM and RV32 QEMU.

AMFORTH := $(shell git rev-parse --show-toplevel)
PRELOAD := $(AMFORTH)/tests/tester.frt $(abspath cyw-mock.frt) $(abspath maptatoo.frt)
TEST_SRC := $(abspath tests.fr)
TIMEOUT ?= 10s

.PHONY: test test-arm test-rv

test: test-arm test-rv

test-arm:
	$(MAKE) -C $(AMFORTH)/arm/mcu/qemu test TEST=$(TEST_SRC) TESTER="$(PRELOAD)" TIMEOUT=$(TIMEOUT)

test-rv:
	$(MAKE) -C $(AMFORTH)/rv/mcu/qemu test TEST=$(TEST_SRC) TESTER="$(PRELOAD)" TIMEOUT=$(TIMEOUT)
