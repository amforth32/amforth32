---
name: amforth-gdb
description: >-
  Debug AmForth32 hardware-level issues, native assembly codewords, startup/boot
  code, ISRs, CPU faults, and peripheral registers using GDB with OpenOCD
  (`make ocd` / `make gdb`) on physical MCUs or QEMU's GDB server (`make debug`,
  `make socbug`, `-s`/`-S`). Use this skill whenever instruction-level,
  register-level, or hardware debugging is needed beyond the Forth colon-word
  debugger.
---

# AmForth Hardware & Codeword Debugging (GDB / OpenOCD / QEMU)

Use this workflow to debug native assembly `CODEWORD`s, boot/startup code,
interrupt service routines (ISRs), CPU faults, and peripheral registers using
the architecture cross-GDB with OpenOCD (physical boards) or QEMU's built-in
GDB stub.

For high-level Forth colon-word (ITC) debugging (`break`, `s`/`n`/`r`/`c`),
use the `amforth-debugger` skill instead.

## 1. Prerequisites

1. **Matching ELF with debug symbols**: Run `make all` in the target MCU
   directory so `build/amforth.elf`, `build/amforth.sym`, and `build/amforth.lst`
   match the firmware running on QEMU or the board (`ASFLAGS` includes `-g`).
2. **Cross-GDB binaries**: Defined in `core/dev/Makefile` from `TC_DIR`/`CROSS`
   (run `make config` in the MCU directory to inspect paths):
   - ARM: `$(TC_DIR)/bin/arm-none-eabi-gdb` (`GDB`) and `arm-none-eabi-gdb-py`
     (`GDBPY`).
   - RISC-V: `$(TC_DIR)/bin/riscv-none-elf-gdb` (`GDB`) and
     `riscv-none-elf-gdb-py3` (`GDBPY`).
3. **Hardware safety**: Do **not** run `make flash`, `make load`, GDB `load`, or
   `monitor flash erase_*` unless the user explicitly requested programming
   flash. Do not overwrite or expose local `.env` files.

## 2. Target GDB Server & Port Matrix

Run from the target MCU directory:

| Target Directory | Start GDB Server | GDB Port | GDB Connect Command | Notes |
| :--- | :--- | :--- | :--- | :--- |
| `arm/mcu/qemu` | `make debug` (or `make debug ARGS=-S` to start halted) | `:1234` | `target remote :1234` | `make gdb` starts TUI (`tui-full.gdb`); use `make shell QEMU_ARGS="-s"` (or `"-s -S"`) to combine GDB + `amforth-shell` |
| `rv/mcu/qemu` | `make debug` (pty + `-s`) or `make socbug` (`:4444` + `-s`) | `:1234` | `target remote :1234` | `make gdb` starts TUI (`tui-full.gdb`); `make shell QEMU_ARGS="-s"` also combines GDB + `amforth-shell` |
| `arm/mcu/lm4f120` | `make debug` (`-s`) | `:1234` | `target remote :1234` | `make gdb` starts TUI (`tui-full.gdb`) |
| `arm/mcu/linux` | `make debug` (`qemu-arm-static -g 1234`, starts halted) | `:1234` | `target remote localhost:1234` | Linux host only; `make gdb` starts TUI |
| `arm/mcu/pico2` (`pico2-min`, `pico2-tp`) | `make ocd` (CMSIS-DAP, Cortex-M33 core 0) | `:3333` (`GDB_PORT`) | `target extended-remote :3333` | `make gdb` connects without TUI; `source amforth.gdb` inside GDB |
| `rv/mcu/pico2` | `make ocd` (CMSIS-DAP, Hazard3 `rv0`) | `:3333` (`GDB_PORT`) | `target extended-remote :3333` | `make gdb` connects without TUI; `source amforth.gdb` inside GDB |
| `arm/mcu/ra4m1` | `make ocd` (CMSIS-DAP SWD, R7FA4M1AB) | `:50000` (telnet `:50002`) | `target extended-remote localhost:50000` | `make gdb` starts TUI (`tui-full.gdb`) |
| `rv/mcu/ch32v307` | `make ocd` (`dev/wch-riscv.cfg`) | `:3333` | `target extended-remote :3333` | `make gdb` starts TUI (`tui-full.gdb`) |

### Starting the server

- **QEMU**:
  - For standalone GDB debugging: `make debug` (or pass `-gdb tcp:127.0.0.1:<port> -S`
    to QEMU directly to avoid colliding with `:1234` and to halt at the reset
    vector before executing the first instruction).
  - For interactive Forth console + GDB simultaneously (e.g. to trigger a
    specific codeword from Forth and break inside it in GDB): start
    `PYTHONUNBUFFERED=1 make shell QEMU_ARGS="-s"` in one background task and
    attach GDB to `:1234` from another.
- **Physical MCU**:
  - Start `make ocd` as a background task and wait until OpenOCD reports
    listening on its GDB port (`3333` or `50000`).
  - On Pico 2 with a blank/BOOTSEL flash, run `make arm` (or `make riscv`)
    before `make ocd` if needed.

## 3. Running GDB from an Agent (Batch & Plain CLI)

- **Avoid `tui-full.gdb` / `tui-basic.gdb` in non-TTY agent shells**: Most
  `make gdb` rules pass `-ex "source tui-full.gdb"`, which opens curses TUI and
  corrupts or hangs non-interactive pipes. Use `make gdb` for human interactive
  terminals; from an agent, invoke the cross-GDB binary directly in `-batch` or
  plain CLI mode with `source amforth.gdb`.
- **Sandbox note**: Connecting GDB to a local TCP port (`:1234`, `:3333`,
  `:50000`) or running OpenOCD over USB requires running outside a restricted
  network/USB sandbox.
- **Always pass the AmForth search directories** so `source amforth.gdb` (and
  optional Python helpers) resolve:
  ```bash
  -ex "directory /Users/Shared/amforth32/core/dev" -ex "directory ../../dev"
  ```

### Batch GDB template (QEMU example)

```bash
cd arm/mcu/qemu
$(make -s config | awk '/TC_DIR/{tc=$3} /CROSS/{c=$3} END{print tc"/bin/"c"gdb"}') \
  -batch --quiet build/amforth.elf \
  -ex "directory $(git rev-parse --show-toplevel)/core/dev" \
  -ex "directory ../../dev" \
  -ex "source amforth.gdb" \
  -ex "target remote 127.0.0.1:1234" \
  -ex "hbreak PFA_PLUS" \
  -ex "continue" \
  -ex "x/6i \$pc" \
  -ex "info reg r6 r7 r8 r9 r10 r11 sp lr pc" \
  -ex "disconnect"
```

### Enabling the Python Forth unwinder without TUI

Using `GDBPY` (`arm-none-eabi-gdb-py` / `riscv-none-elf-gdb-py3`), source
`gdb_shared.py` and `gdb_backtrace.py` (skip `gdb_tui.py` and `tui-full.gdb`):

```bash
-ex "source amforth.gdb" \
-ex "source gdb_shared.py" \
-ex "source gdb_backtrace.py" \
-ex "bt"
```

With `gdb_arch.py` sourced on ARM, you can also print formatted Forth registers
and automatic Cortex-M fault decoding in batch mode:

```bash
-ex "source gdb_arch.py" \
-ex 'python print("\n".join(register_lines(gdb.selected_frame())))'
```

## 4. AmForth VM Registers & Breakpoint Conventions

### Register map (`arm/readme.md`, `rv/readme.md`)

| VM Role | ARM (Thumb-2 Cortex-M) | RISC-V (RV32IM) | Notes |
| :--- | :--- | :--- | :--- |
| `TOS` (Top of Data Stack) | `r7` | `s3` | Cached top cell |
| `DSP` (Data Stack Pointer) | `r8` | `s4` | Points to NOS (grows downward) |
| `FW` (Word Pointer) | `r9` | `s1` | Current XT / PFA |
| `FIP` (Forth IP) | `r10` | `s2` | Next ITC cell pointer |
| `UP` (User Pointer) | `r11` | `s6` | Active task User Area |
| `RSP` (Return Stack Pointer) | `sp` (`r13`) | `s5` | ARM uses `sp` (MSP in ISRs) |
| `DEBUG` (Forth debugger hook) | `r6` | `s7` | Active when `WANT_DEBUGGER == YES` |
| Scratch / Interrupt | `r0`-`r5`, `r12` | `t0`-`t6`, `a0`-`a7`, `s8`-`s11` (`s11` trap frame) | Preserve VM regs in codewords |

### Where to place breakpoints

- **Native `CODEWORD`s**: Machine instructions start at `PFA_<SYMBOL>` (look up
  exact names in `build/amforth.sym` or `build/amforth.lst`, e.g., `PFA_PLUS`,
  `PFA_COLD`, `PFA_BREAK`). Set `hbreak PFA_<SYMBOL>`.
  - On ARM, `PFA_*` labels carry the Thumb bit (`.thumb_func`); GDB handles
    symbolic `hbreak PFA_<SYMBOL>` automatically.
- **Colon (`COLON`) words**: `PFA_<SYMBOL>` is an **ITC pointer array**, not
  executable machine code. Do **not** set `hbreak PFA_<COLONWORD>`—instead use
  `bde &XT_<SYMBOL>` (or break at `DO_EXECUTE` conditional on `$r9 == &XT_<SYMBOL>`
  on ARM / `$s1 == &XT_<SYMBOL>` on RV), or use the `amforth-debugger` skill.
- **Hardware breakpoints (`hbreak`)**: Always prefer `hbreak` on XIP/flash
  targets (Pico 2, RA4M1, CH32V307) because software breakpoints cannot patch
  read-only flash. MCUs have a limited number of hardware comparators (typically
  4–8), so `delete` old breakpoints as you go.
- **Halted-at-reset gotcha**: With QEMU `-S` or OpenOCD `monitor reset halt`,
  `pc` is already at the reset entry (`_start` / `PFA_COLD`). Setting a
  breakpoint on the current `pc` and running `continue` steps past it—step with
  `si` or break on a subsequent label instead.

## 5. Built-in AmForth GDB Commands

Sourced from `core/dev/amforth-core.gdb` and `{arm|rv}/dev/amforth.gdb`:

| Command | Purpose |
| :--- | :--- |
| `bb` | `hbreak PFA_BREAK` — halt in GDB whenever Forth executes `break`. |
| `bde [&XT_WORD]` | `hbreak DO_EXECUTE` (optionally only when `FW == &XT_WORD`) and auto `step 2` into the word's code. |
| `.lfa <addr>`, `.ffa <addr>`, `.nfa <addr>`, `.cfa <addr>`, `.pfa <addr>` | Decode a Forth dictionary header and its body (codeword source or next 6 ITC cells). |
| `.mps` | Print `DP` and `VP` memory pointers. |
| `.fc` | Dump flash cache pointers (`DP_ram`, `DP_FLASH_ram`, `FORTH_WORDLIST_ram`, `DP_CACHE_ram`, `FLASH_CACHE_ram`). |
| `.s` / `.r` | Dump data stack / return stack. **Caveat**: these macros reference `&RAM_upper_datastack` / `&RAM_upper_returnstack`; on multitask builds where symbols are `RAM_upper_TASK0_*`, inspect manually (`p/x $r7`, `x/8wx $r8`, `x/8a $sp` on ARM; `p/x $s3`, `x/8wx $s4`, `x/8a $s5` on RV) or use `gdb_backtrace.py` (`bt`). |

## 6. Common Hardware Debugging Recipes

### Stepping a native `CODEWORD`

1. Find the word's `PFA_*` symbol in `build/amforth.sym`.
2. Attach GDB, run `hbreak PFA_<WORD>`, and trigger the word from `make shell`
   or boot.
3. Inspect disassembly (`x/10i $pc`), VM registers, and stack memory; step
   instruction-by-instruction with `si` (step into calls) or `ni` (step over
   `bl`/`jal`). Confirm every path ends with `NEXT` (`b DO_NEXT`) and preserves
   callee-saved VM registers.

### Diagnosing ARM Cortex-M Faults (HardFault / BusFault / UsageFault)

1. Halt or break in the fault handler (check vector table / `build/amforth.sym`).
2. Read fault status and address registers:
   ```gdb
   info reg r0 r1 r2 r3 r6 r7 r8 r9 r10 r11 r12 sp lr pc xpsr msp psp
   x/wx 0xE000ED28   # CFSR (MMFSR | BFSR | UFSR)
   x/wx 0xE000ED2C   # HFSR
   x/wx 0xE000ED34   # MMFAR (valid if CFSR bit 7 set)
   x/wx 0xE000ED38   # BFAR  (valid if CFSR bit 15 set)
   ```
3. Inspect the 8-word hardware-stacked exception frame (`r0 r1 r2 r3 r12 lr pc xpsr`)
   at `$psp` (if `$lr & 4`) or `$msp` (otherwise):
   ```gdb
   x/8wx $msp        # word 6 (+0x18) is the faulting PC
   x/4i *(unsigned int *)($msp + 0x18)
   ```
   Or with `GDBPY` + `gdb_arch.py`, run
   `python print("\n".join(fault_analysis(gdb.selected_frame(), int(gdb.selected_frame().read_register(PSR)) & 0x1ff)))`.

### Diagnosing RISC-V Traps

```gdb
info reg s1 s2 s3 s4 s5 s6 s7 s11 sp ra pc mcause mepc mtval mstatus
x/6i $mepc
```

### Peripherals, Memory Corruption, and OpenOCD `monitor` Controls

- **Peripheral registers**: `x/wx <mmio_addr>` (read 32-bit MMIO register) or
  `set *(unsigned int *)<mmio_addr> = <val>` (write, use cautiously).
- **Watchpoints**: `watch *(unsigned int *)<addr>` (write) or `rwatch` (read)
  to catch stack overflows or unexpected RAM corruption using hardware DWT/trigger
  units.
- **OpenOCD target control** (physical hardware only):
  - `monitor reset halt` — reset MCU and stop at reset vector (startup debugging).
  - `monitor halt` / `monitor resume` / `monitor reset run` — control target
    execution.
  - `monitor mdw <addr> [count]` — read memory via SWD/JTAG.

## 7. Verification & Clean Teardown

1. Confirm GDB loaded the matching ELF (`info files`, no architecture/address
   mismatch) and connected to the expected port.
2. Confirm breakpoints hit at the expected `PFA_*` / handler address and
   disassembly matches `build/amforth.lst`.
3. Before finishing: `delete` temporary breakpoints, resume hardware if it
   should keep running (`continue` or `monitor reset run` + `disconnect`), and
   terminate background `make ocd` / QEMU processes so ports (`1234`, `3333`,
   `50000`) and debug probes are not left locked.
