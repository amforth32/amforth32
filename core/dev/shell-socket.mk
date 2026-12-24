# Shared Makefile support for connecting the AmForth shell to QEMU's
# TCP socket char device.

SOCKET_HOST ?= 127.0.0.1
SOCKET_PORT ?= 4444
SOCKET_TEST_FILE := build/qemu-socket-smoke.frt
.PHONY: socket-test test-transpiler test-debugger

# `-display none` keeps QEMU headless; the shell uses a separate TCP connection
# instead of sharing QEMU's stdio or monitor. The chardev's id is referenced by
# `-serial chardev:amforth`, routing the guest UART through this socket.
#
# QEMU listens on SOCKET_HOST:SOCKET_PORT (`server=on`) and waits for the shell
# client before continuing startup (`wait=on`). Keep SOCKET_HOST on loopback by
# default so the shell port is not exposed to other machines. The shell connects
# to the same endpoint using PySerial's `socket://host:port` URL.
QEMU_SOCKET ?= $(QEMU) -display none \
	-chardev socket,id=amforth,host=$(SOCKET_HOST),port=$(SOCKET_PORT),server=on,wait=on \
	-serial chardev:amforth

AMSHELL_SOCKET = $(AMFORTH)/tools/amforth-shell.py \
	--port socket://$(SOCKET_HOST):$(SOCKET_PORT) \
	--no-error-on-output \
	--sym-file build/amforth.sym

ifeq ($(strip $(MODEM)),)
## Start QEMU and the AmForth shell over a local TCP socket; stop QEMU when the shell exits
shell:
	@set -e; \
	cleanup() { \
		status=$$?; \
		trap - EXIT; \
		if kill -0 "$$qemu_pid" 2>/dev/null; \
		then kill "$$qemu_pid" 2>/dev/null || true; \
		fi; \
		wait "$$qemu_pid" 2>/dev/null || true; \
		exit "$$status"; }; \
	trap cleanup EXIT; \
	trap 'exit 129' HUP; \
	trap 'exit 130' INT; \
	trap 'exit 143' TERM; \
	$(QEMU_SOCKET) $(QEMU_ARGS) & qemu_pid=$$!; \
	sleep 0.5; \
	kill -0 "$$qemu_pid"; \
	$(AMSHELL_SOCKET) -i $(ARGS)
endif

## Run an end-to-end QEMU socket shell smoke test
socket-test:
	@set -e; \
	cleanup() { status=$$?; trap - EXIT; if kill -0 "$$qemu_pid" 2>/dev/null; then kill "$$qemu_pid" 2>/dev/null || true; fi; wait "$$qemu_pid" 2>/dev/null || true; rm -f $(SOCKET_TEST_FILE); if [ "$$status" -eq 0 ]; then echo "QEMU socket test: PASS"; else echo "QEMU socket test: FAIL (exit $$status)" >&2; fi; exit "$$status"; }; \
	trap cleanup EXIT; \
	trap 'exit 129' HUP; \
	trap 'exit 130' INT; \
	trap 'exit 143' TERM; \
	rm -f $(SOCKET_TEST_FILE); \
	$(QEMU_SOCKET) $(QEMU_ARGS) & qemu_pid=$$!; \
	sleep 0.5; \
	kill -0 "$$qemu_pid"; \
	printf '%s\n' ': qemu-socket-smoke 42 ;' 'qemu-socket-smoke 42 = invert abort" QEMU socket smoke test failed"' > $(SOCKET_TEST_FILE); \
	timeout 20s $(AMSHELL_SOCKET) $(SOCKET_TEST_FILE)

## Run transpiler host unit tests and end-to-end QEMU fixture tests (with GAS check)
test-transpiler:
	@test -f build/amforth.elf && test -f build/amforth.sym || \
		{ echo "missing build/amforth.elf or build/amforth.sym: run make all first" >&2; exit 1; }
	python3 -m unittest discover -s $(AMFORTH)/tests/transpiler -p 'test_*.py'
	$(AMFORTH)/tools/run-transpiler-tests.py \
		--sym-file build/amforth.sym \
		--cases-dir $(AMFORTH)/tests/transpiler/cases \
		$(if $(CASE),--case '$(CASE)',) \
		$(if $(UPDATE),--update,) \
		$(if $(ISOLATE),--isolate,) \
		$(if $(VERBOSE),--verbose,) \
		$(if $(NO_ASSEMBLE),,--as "$(AS)" --asflags "$(ASFLAGS)" --includes "$(INCLUDES)") \
		-- $(QEMU) $(QEMU_ARGS)

## Run debugger host unit tests and end-to-end QEMU interactive debugger tests
test-debugger:
	@test -f build/amforth.elf && test -f build/amforth.sym || \
		{ echo "missing build/amforth.elf or build/amforth.sym: run make all first" >&2; exit 1; }
	python3 -m unittest discover -s $(AMFORTH)/tests/debugger -p 'test_*.py'
	$(AMFORTH)/tools/run-debugger-tests.py \
		--sym-file build/amforth.sym \
		--cases-dir $(AMFORTH)/tests/debugger/cases \
		$(if $(CASE),--case '$(CASE)',) \
		$(if $(UPDATE),--update,) \
		$(if $(ISOLATE),--isolate,) \
		$(if $(VERBOSE),--verbose,) \
		-- $(QEMU) $(QEMU_ARGS)
