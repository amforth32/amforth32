# Self-Describing `trace_stack` and Unhandled ISR Throws

## Goals

1. Make `trace_stack` self-contained so it can be decoded without consulting live task `UA` state (`USER_RP`, `USER_IP`) or external context.
2. Encode the trace source (task number or interrupt number), return-stack depth, and throw code in a fixed-location header at the top of `trace_stack`.
3. Support capturing unhandled `throw`s from:
   - The operator task (`quit`'s top-level `catch`)
   - Background tasks (unhandled `throw`)
   - Interrupt handlers (unhandled `throw` in ARM Cortex-M and generic RV32IM ISRs)
4. Fix the existing off-by-one write past `RAM_upper_trace_stack` in `task.save.trace` and prevent buffer overruns when copying deep or corrupted stacks.

> **Scope note:** CH32-specific ISR/mtpause files (`rv/mcu/ch32v307/`) are intentionally excluded; CH32 should be migrated to the generic RV ISR handling.

---

## Current Limitations

- **External dependency on `UA`**: `trace.bt` ([core/src/mtask.f](../core/src/mtask.f)) reads `USER_RP` and `USER_IP` from `up@` to interpret `trace_stack`. This requires that no `pause` occur before `trace.bt` runs ([core/words/prompt-error.s](../core/words/prompt-error.s)) and cannot work for an ISR trace inspected later.
- **No source or error code**: `trace_stack` is a raw copy of RS cells with no indication of which task/interrupt threw or what exception code was raised.
- **Off-by-one write**: `task.save.trace` starts at `USER_RP0` and `RAM_upper_trace_stack` with post-decrement, copying one cell at `[USER_RP0]` (pad) into `[RAM_upper_trace_stack]` (4 bytes past the end of `trace_stack`, which currently has no `pad` in [core/amforth32.s](../core/amforth32.s)).
- **ISRs cannot safely `throw`**: On ARM Cortex-M ([arm/isr.s](../arm/isr.s)) and RV QEMU ([rv/isr.s](../rv/isr.s)), `UP` still points to the interrupted task during an ISR. A `throw` inside an ISR currently:
  - Overwrites the interrupted task's saved registers via `task.save`.
  - Reads the interrupted task's `USER_HANDLER` (typically `quit`'s `catch`) and unwinds into the interrupted task's stack while still in interrupt context.

---

## Memory Layout and Header Encoding

### Allocation (`core/amforth32.s`)

Keep `trace_stack` as a descending buffer (consistent with all return stacks in AmForth 32) and reserve two header cells at the top plus `pad`:

```asm
.if WANT_THROWTXT == YES
.equ trace_header_size, 2 * cellsize
RAMALLOT trace_stack, returnstack_size + trace_header_size, pad
.endif
```

```
Address                                       Contents
-------------------------------------------   -----------------------------------------
RAM_upper_trace_stack                         (one past buffer; never written)
RAM_upper_trace_stack - 4                     Header word: [I:1 | id:15 | depth:16]
RAM_upper_trace_stack - 8                     Throw code (signed 32-bit cell)
RAM_upper_trace_stack - 12                    RS frame[depth-1] (oldest, from rp_base-4)
...
RAM_upper_trace_stack - (depth + 2) * 4       RS frame[0]       (newest, from rp_top)
...
RAM_lower_trace_stack                         Lowest valid address in buffer
```

Key properties:
- **Fixed header offsets**: Readers (`trace.bt`, GDB) always find the header at `RAM_upper_trace_stack - 4` and the throw code at `RAM_upper_trace_stack - 8` without needing to know `depth` first.
- **Atomic snapshot**: Interrupts are masked for the duration of `trace.save` so an ISR cannot preempt mid-copy and tear `trace_stack`.
- **Clamping**: If the source return stack exceeds `returnstack_size`, copy only the newest `returnstack_size / cellsize` frames (closest to the throw site) and clamp `depth` accordingly.

### Header Word Bit Layout

```
  31   30               16 15                0
+----+--------------------+-------------------+
| I  |     id (15-bit)    |   depth (16-bit)  |
+----+--------------------+-------------------+
```

| Field | Bits | Meaning |
| --- | --- | --- |
| `I` | 31 | `0` = task, `1` = interrupt. As a signed 32-bit cell, `header < 0` iff interrupt, `header >= 0` iff task. |
| `id` | 30..16 | Unsigned 15-bit task number (`0 .. TASKN-1`) or interrupt/trap slot number (`0 .. 255`). |
| `depth` | 15..0 | Number of saved return-stack **cells** (`0 .. returnstack_size / cellsize`). |

Why bit 31 as a sign-magnitude flag instead of two's-complement `-irq`:
- Avoids the `-0 == 0` collision between **task 0** (operator) and **interrupt slot 0**.
- Preserves the "non-negative = task, negative = interrupt" sign test (`0<`).
- Decodes in Forth without arithmetic right shift or sign extension:
  - `dup 0<` -> `isr?` flag
  - `16 rshift $7fff and` -> `id` (works identically for both tasks and interrupts)
  - `$ffff and` -> `depth` (in cells)
- Stays human-readable in hex dumps (e.g. `0x80100005` = interrupt 16, depth 5; `0x00010005` = task 1, depth 5).
- Zero-initialized BSS (`0x00000000`, `depth = 0`) cleanly represents "no trace recorded".

### Dropping `USER_IP` from `trace.bt`

Because `throw` is a `COLON` word, the return address of the word that called `throw` is already the top cell on the return stack (`frame[0]`). `USER_IP` saved by `task.save` inside `throw` only pointed inside `throw` itself. Dropping the `USER_IP` lookup from `trace.bt` removes the last dependency on `UA`.

---

## ISR Context Isolation (`USER_HANDLER` and Interrupt Slot)

Before an ISR can safely execute `throw` (handled via an ISR-local `catch` or unhandled into `trace_stack`), each ISR invocation must isolate `USER_HANDLER` from the interrupted task (or outer ISR) and expose its RS base and interrupt number.

### ARM Cortex-M (`arm/isr.s`, `arm/words/exiti.s`)

Currently `isrstub` stashes `sp` (MSP) and optional `USER_DEBUG_BREAK` on the interrupted task's `PSP`. Extend that saved frame on `PSP` to include `USER_HANDLER` (pushed/popped in LIFO order, so nested interrupts work automatically):

On `isrstub` entry (pushing onto `PSP`, downward):
1. Save `sp` (MSP, right after `push {r4-r11, lr}`) -> `[PSP, #-4]!`
2. Save `[UP, #USER_HANDLER]` -> `[PSP, #-4]!`, then zero `[UP, #USER_HANDLER]`
3. If `WANT_DEBUGGER == YES`: save `[UP, #USER_DEBUG_BREAK]` -> `[PSP, #-4]!`, then zero it and `DEBUG`

Define symbolic `PSP` frame offsets (e.g. in a shared ARM include or `arm/isr.s`) so `isrstub`, `(exiti)`, and `trace.save` stay in lockstep:
- `WANT_DEBUGGER == YES`: `PSP+0 = DEBUG_BREAK`, `PSP+4 = HANDLER`, `PSP+8 = MSP`
- `WANT_DEBUGGER == NO`: `PSP+0 = HANDLER`, `PSP+4 = MSP`

On `(exiti)` exit (popping from `PSP`, upward):
1. If `WANT_DEBUGGER == YES`: pop `USER_DEBUG_BREAK`
2. Pop `USER_HANDLER` -> `[UP, #USER_HANDLER]`
3. Pop `sp` (MSP), discarding any leftover ISR RS entries
4. `pop {r4-r11, lr}` and `bx lr` (restores interrupted task's `DSP`, `TOS`, `FIP`, `UP`, etc.)

For `trace.save` in ISR mode (`.if CORTEXM == YES`):
- **Interrupt ID**: `mrs r0, ipsr`
- **RS top**: live `sp` (MSP)
- **RS base**: saved `MSP` read from `[PSP + PSP_OFF_SP]`, minus `cellsize` (see note below on the dummy `FIP` cell)

> On ARM Linux (`CORTEXM == NO`), `isrstub` is not assembled and `in-isr?` is always `0`; guard the Cortex-M ISR branch in `trace.save` with `.if CORTEXM == YES`.

### Generic RV32IM (`rv/mcu/qemu/qemu.startup`, `rv/isr.s`, `rv/words/exiti.s`)

`isrstub` already allocates a per-interrupt trap frame at `s11` on `ISR_stack`. Add two fields to the trap frame:

```asm
.equ TF_CLAIM       , 104
.equ TF_MEPC        , 108
.equ TF_MSTATUS     , 112
.equ TF_SLOT        , 116   # resolved interrupt slot (mcause or PLIC_SLOT_BASE + claim)
.equ TF_HANDLER     , 120   # interrupted USER_HANDLER(s6)
.if WANT_DEBUGGER == YES
.equ TF_DEBUG_BREAK , 124
.equ TF_SIZE        , 128
.else
.equ TF_SIZE        , 124
.endif
```

- In `rv/isr.s`:
  - Right after resolving the trap slot `t0` (after PLIC claim adjustment, before `slli t0, t0, 2`), store `sw t0, TF_SLOT(s11)`. This gives the true vector slot even for PLIC external interrupts (`mcause == 11`) and remains intact across nested interrupts.
  - On the Forth-handler path (after confirming a non-zero RAM vector and incrementing `IN_ISRQ_ram`), save `USER_HANDLER(s6)` into `TF_HANDLER(s11)` and store `zero` into `USER_HANDLER(s6)`.
- In `rv/words/exiti.s`:
  - Restore `USER_HANDLER(s6)` from `TF_HANDLER(s11)` **above** `_trap_restore` (right after decrementing `IN_ISRQ_ram`) so the non-Forth `_trap_return` fast path never touches `USER_HANDLER`.
  - `_trap_restore` then completes any PLIC claim, restores all saved registers (`ra`, `t0-t6`, `a0-a7`, `s1-s10`, `mepc`, `mstatus`), pops old `s11` from the restored `s5`, and executes `mret`.

For `trace.save` in ISR mode:
- **Interrupt ID**: `lw id, TF_SLOT(s11)`
- **RS top**: live `s5`
- **RS base**: `s11 - cellsize` (see below)

### Skipping the Dummy `FIP` Pushed by ISR Entry

On both ARM Cortex-M and RV32IM, `isrstub` enters the Forth ISR word via `DO_EXECUTE` -> `DO_COLON`, which pushes the **interrupted task's `FIP`** onto the ISR's return stack as the very first (bottom-most) cell (`[isr_rs_base - 4]`). Actual ISR call frames begin one cell below that (`[isr_rs_base - 8]`).

Subtracting `cellsize` from `isr_rs_base` (`rp_base = isr_rs_base - cellsize`) skips that unrelated `FIP` so ISR backtraces contain only frames belonging to the interrupt handler.

---

## Primitive: `trace.save` (replacing `task.save.trace`)

Implement `NOCODE "trace.save", TRACE_SAVE` (`( n -- )`, where `n` is the throw code) in [arm/words/mtpause.s](../arm/words/mtpause.s) and [rv/words/mtpause.s](../rv/words/mtpause.s).

Algorithm:
1. Pop `n` (throw code) from the data stack (`TOS`).
2. Save and mask interrupts (`primask` + `cpsid i` on Cortex-M; `csrrci mstatus, 0x8` on RV).
3. Load `IN_ISRQ_ram`:
   - **If `0` (task context)**:
     - `rp_top  = [UP + USER_RP]` (saved by `task.save` at the start of `throw`)
     - `rp_base = UP + USER_RP0`
     - `id = (UP - RAM_TASK0) / TASK_BLOCK_SIZE` (computed via a simple subtraction loop since `TASKN` is small and `TASK_BLOCK_SIZE` need not be a power of 2)
     - `isr_bit = 0`
   - **If non-zero (ISR context)**:
     - `rp_top  = live RP` (`sp` on ARM; `s5` on RV)
     - `rp_base = isr_rs_base - cellsize` (`[PSP + PSP_OFF_SP] - 4` on ARM Cortex-M; `s11 - 4` on RV)
     - `id = ipsr` (ARM Cortex-M) or `TF_SLOT(s11)` (RV)
     - `isr_bit = 0x8000`
4. Compute `bytes = rp_base - rp_top`:
   - If `bytes <= 0` (signed): `depth = 0`, skip copy.
   - If `bytes > returnstack_size`: clamp `bytes = returnstack_size` and set `rp_base = rp_top + bytes` (retaining the newest frames).
   - `depth = bytes >> 2`.
   - Copy `depth` cells downward:
     - `src = rp_base - 4`, `dst = RAM_upper_trace_stack - 12`
     - Loop `depth` times: `[dst] = [src]; src -= 4; dst -= 4`.
5. Store `n` (throw code) at `[RAM_upper_trace_stack - 8]`.
6. Build `header = ((isr_bit | (id & 0x7fff)) << 16) | (depth & 0xffff)` and store at `[RAM_upper_trace_stack - 4]`.
7. Restore interrupt mask and `NEXT`.

Note that `trace.save` is a `NOCODE` word, so calling it from `throw` (or `quit`) does not push anything onto the return stack.

### Primitive: `isr#` (`( -- n )`)

Add a small architecture primitive `CODEWORD "isr#", ISRNUM` (in [arm/words/exiti.s](../arm/words/exiti.s) / [rv/words/exiti.s](../rv/words/exiti.s), or `mtpause.s`) returning the active interrupt slot number (or `0` when not in an ISR):
- **ARM Cortex-M** (`.if CORTEXM == YES`): `mrs TOS, ipsr` (returns `0` in thread mode, active exception/IRQ vector index in handler mode). On `CORTEXM == NO`, returns `0`.
- **Generic RV32IM**: if `IN_ISRQ_ram` is non-zero, load `TF_SLOT(s11)`; otherwise return `0`.

Keeping `isr#` separate from `trace.save` keeps `trace.save` single-purpose, reuses `trap-` in Forth, works even when `WANT_THROWTXT == NO`, and is useful to shared Forth ISR handlers as well.

---

## Forth-Level Flow Changes

### `throw` (`core/src/throw.f` -> `core/words/throw.s`)

```forth
: throw \# ( k*x n -- k*x | i*x n ) if n !=0 jump to just after corresponding CATCH
    ?dup if
        in-isr? @ 0= if
{{ .if WANT_THROWTXT == YES }}
            task.save
{{ .endif }}
        then
        handler @ ?dup if
            \ handled throw (in either a task or an ISR with its own CATCH)
            rp!
            r> handler !
            r> swap >r
            sp!
            drop
            r>
        else
            \ unhandled throw
{{ .if WANT_THROWTXT == YES }}
            dup trace.save
{{ .endif }}
            in-isr? @ if
                isr.disarm if isr# trap- then
                drop (exiti)
            then
            operator? not if
                task.failed up@ symbol USER_STATUS + !
                up@ task.next if up@ suspend task.load then
            then
        then
    then ;
```

Case-by-case behavior:
1. **`0 throw`**: No-op.
2. **Task, caught (`in-isr? == 0`, `handler != 0`)**: Saves task state (`USER_RP` at throw site) and unwinds to `catch`. Does **not** touch `trace_stack`, so ordinary `catch` blocks in user code or tests never clobber an earlier unhandled ISR/task trace.
3. **Task, unhandled (`in-isr? == 0`, `handler == 0`)**: Calls `task.save`, snapshots into `trace_stack` via `dup trace.save`, marks background tasks `task.failed`, unlinks, and switches to the next active task.
4. **ISR, caught (`in-isr? != 0`, `handler != 0`)**: Skips `task.save` (preserving the interrupted task's `UA`), unwinds to the ISR's own `catch` frame, and does not touch `trace_stack`.
5. **ISR, unhandled (`in-isr? != 0`, `handler == 0`)**: Skips `task.save`, snapshots the ISR's live RS + interrupt slot + throw code into `trace_stack`, optionally disarms the faulting RAM vector slot (`isr.disarm if isr# trap- then`), and exits cleanly via `(exiti)` (restoring the interrupted task's registers, `USER_HANDLER`, stacks, and interrupt state).

### `quit` (`core/src/quit.f` -> `core/words/quit.s`)

Align `quit.f` and `quit.s` so `trace.save` runs only when `catch` returns non-zero:

```forth
['] interpret catch
?dup if
{{ .if WANT_THROWTXT == YES }}
    \ No colon words between CATCH and TRACE.SAVE so unwound RS cells stay intact.
    dup trace.save
{{ .endif }}
    dup -2 < if
        .error
    then
    {{ .word XT_DOBRANCH, PFA_QUIT }}
then
```

> **Note:** Saving `TASK0`'s trace in `quit` (after `catch` unwinds) keeps normal nested `catch` calls from overwriting `trace_stack`. As before, there is a small window between `catch` returning and `trace.save` running where an interrupt on Cortex-M pushes onto `PSP` and could overwrite unwound cells below `RP`. That is acceptable for interactive `quit` errors and unchanged from today.

### `trace.bt` and `.error` (`core/src/mtask.f`, `core/words/mtask-common.s`, `core/words/prompt-error.s`)

Expose `trace.bt` as a public `COLON` word (so it can be called interactively after an ISR or background task throws), and optionally add `trace.clear` (`0 RAM_upper_trace_stack cell- !`).

`trace.bt` reads exclusively from `trace_stack`:
1. Fetch `header = (RAM_upper_trace_stack - 4) @`.
2. Extract `depth = header $ffff and`. If `0=`, print `BT: (empty)` (or return silently if called from `.error`) and exit.
3. Extract `isr? = header 0<` and `id = header 16 rshift $7fff and`.
4. Fetch `err = (RAM_upper_trace_stack - 8) @`.
5. Print a concise prefix showing source and error code, e.g.:
   - Task 0, error -13: `BT: [T0 -13] ...`
   - ISR 15, error -4: `BT: [I15 -4] ...`
   (Keeping the `BT:` prefix preserves compatibility with existing conventions.)
6. Loop from `RAM_upper_trace_stack - (depth + 2) * cell` up to `RAM_upper_trace_stack - 2 * cell` by `cell`, calling `i @ .ip`.

In [core/words/prompt-error.s](../core/words/prompt-error.s):
- Remove the obsolete comment warning against `pause` before `XT_TRACEDOTBT` (since `trace.bt` no longer reads `UA`).
- `.error.default` continues to print `err? type` and ` ?? <err> <in>` after `trace.bt cr`, avoiding duplicated error text.

---

## Faulting ISR Disarm Policy (`isr.disarm`)

When an ISR executes an unhandled `throw`, it jumps straight to `(exiti)`—potentially before clearing a periodic timer or peripheral pending flag.

To prevent a faulting periodic ISR from repeatedly re-throwing and overwriting `trace_stack`, disarming is controlled by a runtime boolean `VALUE` in [core/words/isr-common.s](../core/words/isr-common.s):

```asm
VALUE "isr.disarm", ISRDOTDISARM, -1 /* disarm trap slot on unhandled ISR throw */
END ISRDOTDISARM
```

- **Default (`true` / `-1`)**: On an unhandled ISR `throw`, `throw` runs `isr# trap-` (after `trace.save`), clearing the faulting slot in `ram_vector` so future firings of that interrupt exit immediately via `isrstub` and the captured trace is preserved. (`Flag_init` initializes the `VALUE` to `-1` at boot automatically.)
- **Opt-out (`false to isr.disarm`)**: Leaves the RAM vector slot armed; subsequent interrupts continue invoking the handler (last-writer-wins in `trace_stack`).
- **Caveat for level-triggered peripherals**: Clearing `ram_vector[id]` stops the Forth handler from re-throwing, but if a level-triggered peripheral still asserts its hardware IRQ line without its pending bit cleared, the CPU will still re-enter `isrstub` until the hardware source is masked or cleared.

---

## File-by-File Change List

| File | Change |
| --- | --- |
| [core/amforth32.s](../core/amforth32.s) | Add `trace_header_size` (`2 * cellsize`) and `pad` to `RAMALLOT trace_stack`. |
| [core/words/isr-common.s](../core/words/isr-common.s) | Add `VALUE "isr.disarm", ISRDOTDISARM, -1`. |
| [arm/isr.s](../arm/isr.s) | Save and zero `USER_HANDLER` on `PSP` in `isrstub`; define `PSP` frame offsets. |
| [arm/words/exiti.s](../arm/words/exiti.s) | Restore `USER_HANDLER` from `PSP` in `(exiti)`; add `isr#` (`mrs TOS, ipsr` on Cortex-M, `0` otherwise). |
| [arm/words/mtpause.s](../arm/words/mtpause.s) | Replace `task.save.trace` with `trace.save` (`( n -- )`), handling task & Cortex-M ISR contexts, clamping depth, fixing off-by-one, writing 2-word header. |
| [rv/mcu/qemu/qemu.startup](../rv/mcu/qemu/qemu.startup) | Add `TF_SLOT` and `TF_HANDLER` to trap frame offsets and update `TF_SIZE`. |
| [rv/isr.s](../rv/isr.s) | Save resolved slot into `TF_SLOT(s11)`; save and zero `USER_HANDLER(s6)` into `TF_HANDLER(s11)` on Forth-handler entry. |
| [rv/words/exiti.s](../rv/words/exiti.s) | Restore `USER_HANDLER(s6)` from `TF_HANDLER(s11)` before `_trap_restore`; add `isr#` (reads `TF_SLOT(s11)` when `in-isr?`, else `0`). |
| [rv/words/mtpause.s](../rv/words/mtpause.s) | Replace `task.save.trace` with `trace.save` (`( n -- )`), handling task & RV ISR contexts, clamping depth, fixing off-by-one, writing 2-word header. |
| [core/src/throw.f](../core/src/throw.f) & [core/words/throw.s](../core/words/throw.s) | Guard `task.save` with `in-isr? @ 0=`; call `dup trace.save` on unhandled throws; on unhandled ISR throws disarm via `isr.disarm if isr# trap- then` and exit via `(exiti)`. |
| [core/src/quit.f](../core/src/quit.f) & [core/words/quit.s](../core/words/quit.s) | Align both files to call `dup trace.save` only when `catch` returns non-zero. |
| [core/src/mtask.f](../core/src/mtask.f) & [core/words/mtask-common.s](../core/words/mtask-common.s) | Update `trace.bt` to decode header + throw code + frames solely from `trace_stack` (and expose as `COLON`). |
| [core/words/prompt-error.s](../core/words/prompt-error.s) | Update comments around `XT_TRACEDOTBT`. |
| `tests/` | Add trace/ISR throw test cases (see below). |

---

## Verification Plan

1. **Build and run existing suites**:
   - `arm/mcu/qemu`: `WANT_IGNORECASE=1 make tests`
   - `rv/mcu/qemu`: `WANT_IGNORECASE=1 make tests`
   - `arm/mcu/linux`: `WANT_IGNORECASE=1 make tests` (verifies `CORTEXM == NO` build)
   - Test both `WANT_DEBUGGER = NO` and `WANT_DEBUGGER = YES` (verifies `PSP` and `TF_*` frame offsets on ARM and RV).
2. **New targeted tests**:
   - **Operator uncaught throw**: Trigger a throw to `quit`, verify header (`I=0, id=0, depth>0`), throw code, and `trace.bt` output (including after `pause`).
   - **Caught throw isolation**: Verify `['] ... catch` does not overwrite an existing `trace_stack`.
   - **Background task unhandled throw**: Verify header (`I=0, id=task#`), throw code, frames, and `task.failed` status.
   - **ISR unhandled throw** (ARM SysTick in `tests/interrupts.fr` and RV timer/PLIC): Trigger a throw from a helper word called by an ISR; verify:
     - Header has `I=1`, expected interrupt slot `id`, exact depth (no bogus interrupted-task `FIP` frame), and expected throw code.
     - With default `isr.disarm` (`true`), the faulting trap slot is cleared (`trap@` becomes `0`) and the handler only runs once.
     - With `false to isr.disarm`, the trap slot remains armed and subsequent interrupts keep firing.
     - Interrupted task continues cleanly with its `USER_HANDLER`, `UA`, data stack, and return stack intact.
   - **ISR caught throw**: Use `catch` inside an ISR; verify it catches cleanly without disturbing the interrupted task's `USER_HANDLER` or overwriting `trace_stack`.
   - **Nested ISR throw** (e.g. extending `tests/interrupts-rv-nested.fr`): Throw unhandled inside the inner ISR; verify inner ISR slot/trace is captured and the outer ISR and interrupted task both resume cleanly.
   - **Boundary / clamping**: Confirm nothing is written at `RAM_upper_trace_stack` (canary word in pad stays untouched) and deep stacks clamp cleanly to `returnstack_size / cellsize`.
