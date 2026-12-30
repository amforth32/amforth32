---
name: amforth-debugger
description: >-
  Debug AmForth32 Forth colon words interactively using the internal Forth
  debugger (core/words/debugger.s) over `make shell` (amforth-shell.py). Use
  this skill when stepping through Forth words, setting `break` or `|| break`
  breakpoints, inspecting data/return stacks and ITC execution, or diagnosing
  runtime bugs in Forth code on QEMU or physical MCU targets.
---

# AmForth Internal Forth Debugger

Use this workflow to debug Forth colon (ITC) words with AmForth32's built-in
debugger (`core/words/debugger.s`, `core/words/debugger2.s`,
`core/words/barbar.s`) connected through `make shell` (`tools/amforth-shell.py`).

## 1. Prerequisites

1. **Debugger enabled in target build**: The target's `config.inc` must set
   `.equ WANT_DEBUGGER, YES` (default in `core/config.inc` is `NO`; enabled by
   default in `arm/mcu/qemu`, `rv/mcu/qemu`, `arm/mcu/pico2`, and
   `rv/mcu/pico2`).
2. **Matching build & symbol table**: Ensure `build/amforth.elf` and
   `build/amforth.sym` exist and match the firmware running on QEMU or hardware
   (run `make all` from the MCU directory if missing or stale). `make shell`
   passes `--sym-file build/amforth.sym` so `amforth-shell.py` resolves XT, RAM,
   and variable addresses in backtraces and ITC dumps.
3. **Word naming check**: Enable/disable words are `+debug` and `-debug`
   (older branches/builds use `debug+` and `debug-`). Check `build/amforth.txt`
   or try `+debug` first and fall back to `debug+` if the target returns `-13`
   (`undefined word`).

## 2. Starting `make shell`

Run `make shell` from the target MCU directory (e.g., `arm/mcu/qemu`,
`rv/mcu/qemu`, `arm/mcu/pico2`, `rv/mcu/pico2`). Always set
`PYTHONUNBUFFERED=1` when stdout is not a TTY so shell output flushes
immediately.

### QEMU targets (`arm/mcu/qemu`, `rv/mcu/qemu`)

`make shell` is usually all that is needed. Via `core/dev/shell-socket.mk`,
when `MODEM` is unset it starts QEMU headless on a loopback TCP socket
(`127.0.0.1:4444`), connects `amforth-shell.py --sym-file build/amforth.sym -i`,
and automatically terminates QEMU when the shell exits:

```bash
cd arm/mcu/qemu
PYTHONUNBUFFERED=1 make shell
```

Optional overrides:
- `SOCKET_PORT=4455` — use another loopback port if `4444` is busy (keep
  `SOCKET_HOST=127.0.0.1`).
- `TARGET=VIRT` — select a non-default target in multi-target directories
  (e.g., `arm/mcu/qemu` defaults to `MPS2`).
- `ARGS="--timeout 30 --tee build/debug.log"` — pass extra flags to
  `amforth-shell.py`.

### Physical hardware targets

Connect to the running board's serial console by setting `MODEM` to the host
tty device path (or using the `MODEM` already configured in the target's
git-ignored `.env` file—do not overwrite or expose `.env`):

```bash
cd arm/mcu/pico2
PYTHONUNBUFFERED=1 make shell MODEM=/dev/cu.usbmodem1101
# Linux example: MODEM=/dev/ttyACM0 or MODEM=/dev/ttyUSB0
```

Notes for physical targets:
- `core/dev/Makefile` only defines the serial `shell` rule when `MODEM` is
  non-empty, and passes `--port $(MODEM)` directly to PySerial (use the full
  `/dev/...` path).
- Default baud rate is `SPEED=115200`; override with `SPEED=<baud>` if needed.
- On QEMU targets, setting `MODEM=<tty>` overrides the socket rule and connects
  to that serial device instead.

### Driving `make shell` from an agent

- **Sandbox note**: QEMU `make shell` connects over TCP `127.0.0.1:<port>` and
  physical `make shell` opens `/dev/...`, so run outside the sandbox if
  sandboxed execution fails with `Operation not permitted`.
- **Interactive session (exploratory debugging)**: Start
  `PYTHONUNBUFFERED=1 make shell ...` as a background task, wait for the `> `
  prompt, send Forth and debugger lines to stdin (with trailing `\n`), and
  inspect output after each step.
- **Scripted session (reproducible traces)**: Pipe commands directly into
  `make shell`, ending with `#exit`:

```bash
cd arm/mcu/qemu
printf '+debug\n: helper dup * ;\n: demo 3 break helper 1+ ;\ndemo\ns\ns\nn\n.s\nc\n#exit\n' \
  | PYTHONUNBUFFERED=1 make shell SOCKET_PORT=4455
```

- **Always exit cleanly**: If paused at `# `, send `c` (or finish execution)
  before `#exit` on hardware so the board is not left halted inside the
  debugger loop. Sending `#exit` lets `make shell` close the serial port and
  stop QEMU cleanly.

## 3. Enabling the Debugger & Placing Breakpoints

The debugger starts **disabled** at boot (`warm` calls `-debug` / `debug-`).

| Word | Stack | Effect |
| :--- | :--- | :--- |
| `+debug` *(legacy: `debug+`)* | `( -- )` | Enable debugger (`['] debugger debug.break !`). Required after boot/reset. |
| `-debug` *(legacy: `debug-`)* | `( -- )` | Disable debugger (`0 debug.break !`). Existing `break` words become no-ops. |
| `break` | `( -- )` | Pause before the **next** word in the current colon definition (if enabled). |
| `\|\|` | `( -- )` | Immediate guard: skips the rest of the line at compile time when debugger is disabled (`-debug`). |

### Patterns for placing breakpoints

- **Unconditional breakpoint** (toggleable at runtime):
  ```forth
  : buggy ( n -- n' )
      dup break helper + ;
  ```
  Run `+debug` to stop at `break`, or `-debug` to run at full speed without
  recompiling.
- **Zero-overhead conditional breakpoint** (in `.frt` source files):
  ```forth
  : buggy ( n -- n' )
      || break
      dup helper + ;
  ```
  **Important**: Run `+debug` **before** `#include <file>` or compiling words
  that use `||`. Because `||` is `IMMEDIATE` and checks `debug.break @` during
  compilation, compiling while disabled (`-debug`) strips everything after `||`.
- **Upload caveat**: Do **not** execute a word that hits `break` at top level
  inside a file loaded with `#include` / `#require`. File uploads do not use
  interactive debugger framing, so subsequent lines in the file would be fed to
  the debugger prompt. Define words via `#include`, then invoke the entry word
  interactively at `> `.

## 4. Debugger Prompt (`# `) and Commands

When `break` executes while `+debug` is active, the VM intercepts the next
`DO_NEXT` cycle, prints state, and switches the prompt from `> ` to `# `.

| Input at `# ` | Action |
| :--- | :--- |
| `s` | **Step**: execute one ITC cycle (steps *into* colon words; executes native codewords in one step). |
| `n` | **Next**: step *over* called colon words (runs until `rdepth` returns to the current depth). |
| `r` | **Return**: run until the current colon word returns to its caller (`rdepth - 1`). |
| `c` | **Continue**: clear `debug.next` and resume normal execution until the next `break`. |
| `<Forth code>` | **Evaluate**: run arbitrary Forth in the live context and stay at `# `. |

### Useful inspection expressions at `# `

- `.s` — print data stack non-destructively (depth followed by items, TOS first).
- `1 .bt` / `1 .rs` — print return stack backtrace (symbolic / raw addresses).
- `10 1 .itc` — dump the next 10 ITC cells starting from current `IP`.
- `<addr> <len> dump`, `<var> @ .`, `dup hex.` — inspect memory, variables, or
  stack values without disturbing the stack.
- `#show-symbols` — shell directive to list loaded XT, RAM, and variable
  symbols from `build/amforth.sym`.

### Cautions when evaluating Forth at `# `

- Expressions run on the **live** data stack and memory. Keep inspection
  non-destructive unless you intentionally want to patch a stack value or
  variable mid-execution.
- `(evaluate)` inside `debugger` is not wrapped in `catch`. A Forth error
  (undefined word, stack underflow, `abort"`) aborts the debugged execution
  back to the outer `> ` prompt (`DEBUG` is already cleared, so the shell
  recovers cleanly).

## 5. Reading Debugger Output

`debugger` prefixes its output with `|D `, which `amforth-shell.py` formats
automatically using `build/amforth.sym`:

```text
DS(1): 3
RS(9): demo+4 rword.interpret+3 interpret+14 catch+10 0 RAM_upper_TASK0_datastack-8 quit+15 warm+27 0
20003D88 20003D58 helper   <<(IP)<<
20003D8C 000017EC 1+
20003D90 00000BB8 XT_EXIT
20003D94 00000000
20003D98 00000000
#
```

- **`DS(<depth>): <tos> <nos> ...`** — Data stack depth and up to 10 items,
  **top of stack (TOS) leftmost**.
- **`RS(<depth>): <word+offset> ...`** — Return stack backtrace, top caller
  first. `+N` is the offset in cells from the containing word's XT. Raw
  addresses are mapped via `build/amforth.sym` (`XT_*`, `RAM_*`, `*_ram`).
- **ITC window (5 cells from `IP`)**: `<ip_addr> <cell_val> [<name/symbol>]`.
  The line marked `<<(IP)<<` is the **next** word about to execute. Inline
  literal values (after `XT_DOLITERAL`) and branch targets (after
  `XT_DOBRANCH` / `XT_DOCONDBRANCH`) appear as raw hex cells following their
  opcode.

## 6. Verification Checklist

1. Confirm connection: `make shell` prints `|I=loaded ... XT, ... RAM, ... VAR symbols`
   and reaches the `> ` prompt.
2. Confirm debugger is present and enabled: send `+debug` (or `debug+` on older
   branches/builds) and verify ` ok` (no `-13` error).
3. Trigger a `break` and verify the prompt switches to `# ` with `DS(...)`,
   `RS(...)`, and `<<(IP)<<` output.
4. After finding and fixing the bug, remove temporary `break` statements (or
   guard them behind `||`), run `c` if paused, and exit with `#exit`.

## 7. Scope & Limitations

- The Forth debugger hooks the ITC `DO_NEXT` loop via the `DEBUG` register
  (`r6` on ARM, `s7` on RISC-V). It steps through **colon words**; native
  `CODEWORD`s execute atomically in a single `s` step.
- `debug.break` and `debug.next` are per-task `USER` variables.
- Debugging is automatically suspended inside **ISRs** (`arm/isr.s` and
  `rv/isr.s` save/clear `debug.break` and `DEBUG` on ISR entry and restore on
  `exiti`).
- To debug native assembly `CODEWORD`s, ISRs, startup/boot code, or faults at
  the machine-instruction level, use GDB (`make debug` / `make ocd` +
  `make gdb`) instead.
