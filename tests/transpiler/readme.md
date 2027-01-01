# Transpiler Test Suite

The AmForth 32 transpiler spans two halves:

1. **Target side (Forth):** `core/words/tpile.s` and `WANT_TRANSPILER == YES` hooks across `core/words/*.s`, which emit a space-separated token stream on `emit` while compiling into RAM under `+tpile`.
2. **Host side (Python):** `tools/amforth-shell.py`, which preprocesses Forth source (comments and `{ ... }` / `{{ ... }}` pass-through regions), uploads lines to the target under `+tpile`/`-tpile`, captures the token stream, collapses adjacent labels, resolves addresses via `build/amforth.sym`, and emits GNU Assembler ITC code.

This test suite covers both halves across three complementary layers.

## Test Layers

| Layer | Files | How to Run | What It Tests |
| :--- | :--- | :--- | :--- |
| **1. Forth token tests** | `tests/tpile.fr` (included in `tests/tests.frt`) | `make test TEST=tpile` (or `make test`) in `arm/mcu/qemu` or `rv/mcu/qemu` | `+tpile`/`-tpile` lifecycle & search-order restore, `<<$` and its `symbol` alias (`ETPSYM` throw & interpret mode), `tpile.data?` transitions, and exact token emission (`WW`/`Ww`/`WI`/`Wi`/`WV`/`Wv`/`WC`/`Wc`/`WL`/`Wl`/`WF`/`WU`/`WD`/`Wd`/`WA`, `X`, `#`, `$`, `^`, `` ` ``, `S`, `F`, `B`, `L`, `END`, `IMMED`). Skipped automatically on targets with `WANT_TRANSPILER = NO`. |
| **2. End-to-end fixtures + GAS check** | `tests/transpiler/cases/*.test`, `tests/transpiler/asm_stubs.inc`, `tools/run-transpiler-tests.py` | `make test-transpiler` in `arm/mcu/qemu` or `rv/mcu/qemu` | Full Forth → QEMU target tokens → `amforth-shell.py` → ITC `.s` output compared against readable, address-independent fixtures, then assembled with the target cross-assembler (`$(AS) --warn --fatal-warnings`). |
| **3. Host Python unit tests** | `tests/transpiler/test_shell_transpiler.py` | `python3 -m unittest discover -s tests/transpiler -v` (also run by `make test-transpiler`) | Pure-host `amforth-shell.py` logic (`nameToSymbol`, `_translate_address`, `_collapse_adjacent_labels`, `process_transpiled_lines`, pass-through/comment parsing, provenance `#transpile target.s` rewriting, and error paths) without QEMU. |

## Running the Tests

From `arm/mcu/qemu` (with `TARGET=MPS2` or `TARGET=VIRT`) or `rv/mcu/qemu` (after `make all` or `WANT_IGNORECASE=1 make all`):

```sh
# Forth-side token emission tests only
make test TEST=tpile

# Host unit tests + all E2E QEMU fixtures + GAS assembly check
make test-transpiler

# Run a subset of E2E fixtures (name substring or glob)
make test-transpiler CASE='04-control*'

# Print descriptions and shell progress on failures
make test-transpiler VERBOSE=1

# Run every fixture in a fresh QEMU instance (default reuses one QEMU + empty.ram)
make test-transpiler ISOLATE=1

# Skip the GAS cross-assembler check
make test-transpiler NO_ASSEMBLE=1

# Update === Expected === sections after an intentional formatting change
make test-transpiler UPDATE=1
```

Host Python unit tests alone (no QEMU or cross-toolchain required):

```sh
python3 -m unittest discover -s tests/transpiler -v
```

`make test-transpiler` requires `pyserial` (`python3-serial`) and QEMU for the target architecture. Unlike `make test`, it does not require `WANT_IGNORECASE=1` (it works on both default and `WANT_IGNORECASE=1` builds, and on both native and `WANT_ITC=1` builds).

## Fixture Format (`cases/*.test`)

Each file in `tests/transpiler/cases/` is a single self-contained plain-text file divided into `=== <Section> ===` sections:

```text
=== Description ===
Optional human-readable description of what this fixture covers.

=== Input ===
: double \# ( n -- 2n ) double a number
    dup + ;

=== Expected ===
# ================================================================================
# : double \# ( n -- 2n ) double a number
# ================================================================================
COLON "double", DOUBLE /* ( n -- 2n ) double a number */
    # dup + ;
    .word XT_DUP, XT_PLUS, XT_EXIT
END DOUBLE
```

### Section Rules

- **`=== Input ===`** (required): Forth source passed to `amforth-shell.py`'s `transpile_source()`. At most one blank separator line immediately before the next `=== <Section> ===` header is ignored so sections stay visually separated without altering intentional blank lines inside the source.
- **`=== Expected ===`**: Expected transpiled ITC assembly body. The runner validates the leading provenance header (`# transpiling <path> on YYYY/MM/DD HH:MM:SS\n\n`) with a regex and strips it before comparing, so expected outputs never depend on timestamps, checkout paths, or raw memory addresses.
- **`=== Expect-Error ===`**: Mutually exclusive with `=== Expected ===`. A Python regex matched against the `AMForthException` message for negative tests (e.g., unclosed `{` or Forth compilation errors). After an error, the runner also verifies that `-tpile` restored the target to a clean state.
- **`=== No-Assemble ===`** (optional, empty section): Skips the GAS cross-assembler check for a fixture if it intentionally emits non-assemblable fragments.
- **Whitespace:** Comparison is exact line-by-line so indentation, label alignment, and trailing-whitespace regressions are caught immediately.

## GAS Assembly Verification

By default, `make test-transpiler` wraps every passing fixture's transpiled output in a minimal temporary `.s` harness that includes:

- the target's `config.inc`, `build-config.inc`, architecture `macros.inc` (`arm/macros.inc` or `rv/macros.inc`), and `user.inc`;
- `tests/transpiler/asm_stubs.inc` (stub `.equ` constants for test-only symbols such as `TEST_SYM`, `TEST_BYTE_SYM`, and `WANT_TEST_FEATURE`);
- `STARTDICT` followed by `.include "<transpiled-output>"`.

The harness is assembled with the target cross-assembler (`$(AS) --warn --fatal-warnings -o /dev/null ...`), guaranteeing that every generated macro invocation (`COLON`, `NOCOLON`, `IMMED`, `NOIMMED`, `VARIABLE`, `NOVAR`, `NVARIABLE`, `NONVAR`, `CONSTANT`, `NOCON`, `VALUE`, `NOVAL`, `DEFER`, `UVAR`, `DATA`, `NODATA`, `CODEALIAS`, `COLONALIAS`, `STRING`, `CSTRING`, `END`), local label (`1f`/`1b`/`1:`), and `.word`/`.byte` directive is valid ARM and RISC-V GNU Assembler syntax.

## Adding a New Fixture

1. Create `tests/transpiler/cases/<NN>-<topic>.test` with `=== Description ===`, `=== Input ===`, and an initial `=== Expected ===` (or `=== Expect-Error ===`).
2. If the fixture uses new symbolic `.equ` constants in `.if` directives or `.byte` entries, add them to `tests/transpiler/asm_stubs.inc`.
3. Run `make test-transpiler CASE=<NN>-<topic>` in both `arm/mcu/qemu` and `rv/mcu/qemu` to confirm identical output and clean GAS assembly on both architectures.
