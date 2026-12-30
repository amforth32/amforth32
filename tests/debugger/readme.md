# Debugger Test Suite

The AmForth 32 debugger spans two halves:

1. **Target side (Forth + VM hook):** `arm/interpreter.s` / `rv/interpreter.s` (`DO_NEXT` debug hook, `break`, `(exitd)`, `debug_buf`), `core/words/debugger.s` / `debugger2.s` / `barbar.s` (`+debug`, `-debug`, `debug.step`, `debug.rdepth`, `debug.next`, `debug.break`, `||`, `debugger`), and `core/words/backtrace.s` (`.bt`, `.itc`).
2. **Host side (Python):** `tools/amforth-shell.py`, which parses `|D ` debugger output lines in `read_response_interactive()`, translates return-stack and ITC addresses via `build/amforth.sym`, and switches the interactive prompt between `>` and `#`.

This test suite covers both halves across three complementary layers.

## Test Layers

| Layer | Files | How to Run | What It Tests |
| :--- | :--- | :--- | :--- |
| **1. Forth unit tests** | `tests/debugger.fr` and `tests/interrupts.fr` (included in `tests/tests.frt`) | `make test TEST=debugger` (or `make test`) in `arm/mcu/qemu` or `rv/mcu/qemu` | Non-interactive debugger state: default disabled state, `+debug`/`-debug`, `debug.step`/`debug.rdepth`, `break` no-op when disabled, `||` conditional compilation (including multiple lines and EOL), `debug_buf`, `debug.next`, per-task `USER`-variable isolation, and ISR firing during active stepping. Skipped automatically on targets with `WANT_DEBUGGER = NO`. |
| **2. End-to-end transcript fixtures** | `tests/debugger/cases/*.test`, `tools/run-debugger-tests.py` | `make test-debugger` in `arm/mcu/qemu` or `rv/mcu/qemu` | Live interactive debugging sessions through `amforth-shell.py` against QEMU compared against normalized, address-independent `.test` session transcripts covering `+debug`/`-debug`, `||`, `s`/`n`/`r`/`c`, single/multi-line eval & stack mutation, recursion, `break` during stepping, exceptions in eval and debugged code (`catch`/`throw`), control flow & loops & return-stack ops, indirect dispatch (`execute`/`defer`/`does>`/`:noname`), stepping out of the outermost frame, prompt edge cases, and multitasking `pause`. |
| **3. Host Python unit tests** | `tests/debugger/test_shell_debugger.py` | `python3 -m unittest discover -s tests/debugger -v` (also run by `make test-debugger`) | Pure-host `amforth-shell.py` `_load_symbols()`, `_translate_address()` (XT, `*_ram` variables, RAM/stack bounds), and `read_response_interactive()` parsing (`|D DS:`, `|D RS:`, unnamed XT `<<(IP)<<`, multi-line eval, `.itc` in eval, error recovery, >10-item truncation, and `_in_debugger` transitions) without QEMU. |

## Running the Tests

From `arm/mcu/qemu` (with `TARGET=MPS2` or `TARGET=VIRT`) or `rv/mcu/qemu` (after `make all` or `WANT_IGNORECASE=1 make all`):

```sh
# Forth-side debugger unit tests only
make test TEST=debugger

# Host unit tests + all E2E QEMU debugger fixtures
make test-debugger

# Run a subset of E2E debugger fixtures (name substring or glob)
make test-debugger CASE='08-recursion*'

# Print descriptions and raw transcripts on failures
make test-debugger VERBOSE=1

# Run every fixture in a fresh QEMU instance (default reuses one QEMU + empty.ram)
make test-debugger ISOLATE=1

# Update === Session === sections after an intentional formatting change
make test-debugger UPDATE=1
```

Host Python unit tests alone (no QEMU or cross-toolchain required):

```sh
python3 -m unittest discover -s tests/debugger -v
```

`make test-debugger` requires `pyserial` (`python3-serial`) and QEMU for the target architecture. It works on both default and `WANT_IGNORECASE=1` builds.

## Fixture Format (`cases/*.test`)

Each file in `tests/debugger/cases/` is a plain-text interactive transcript divided into `=== <Section> ===` sections:

```text
=== Description ===
Optional human-readable description of what this fixture covers.

=== Session ===
> : w1 10 break dup + ;
	ok
> +debug
	ok
> w1
	DS(1): 10
	RS(+0): w1+4 ...
	dup <<(IP)<<
	+
	XT_EXIT
# c
	ok
> .
	20 ok
```

### Section & Normalization Rules

- **`=== Session ===`** (required): lines starting with `> ` (normal prompt) or `# ` (debugger prompt) are input commands sent to the target; output lines are indented with a leading tab (`\t`). Because prompts are part of the transcript, transitions between normal (`>`) and debugger (`#`) mode are verified automatically.
- **Address-independent normalization:** to keep fixtures identical across ARM and RISC-V builds, the runner normalizes only volatile target fields:
  - strips the `<addr> <xt>` hex columns on ITC lines (both in break frames and `.itc` eval output), stopping break-frame ITC output after `XT_EXIT` and replacing branch target addresses with `<addr>`;
  - normalizes RAM dictionary addresses (`[dp0.ram, dp.ram.max)`) on `DS` to `<ram-addr>` and anonymous `:noname` frames on `RS` (`<8-hex>+<offset>`) to `<noname>+<offset>`;
  - truncates `RS` frames at `rword.interpret`/`interpret`/`quit` (`...`) and expresses return-stack depth relative to the first break in the session (`RS(+0)`, `RS(+1)`, ...);
  - truncates raw addresses in `BT: [T0 -13] ...` error lines while keeping the task ID and throw code.

## Adding a New Fixture

1. Create `tests/debugger/cases/<NN>-<topic>.test` with `=== Description ===` and `=== Session ===` (you can draft just the `> ` / `# ` command lines and populate outputs with `make test-debugger CASE=<NN>-<topic> UPDATE=1`).
2. Review the generated transcript carefully and run `make test-debugger CASE=<NN>-<topic>` in both `arm/mcu/qemu` and `rv/mcu/qemu` to confirm identical output on both architectures.
