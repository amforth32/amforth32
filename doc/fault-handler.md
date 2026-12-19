# ARM fault handler

A supported Cortex-M or QEMU virt task fault becomes `throw` of a code that names the fault. The fault entry returns through the architecture's exception mechanism into the existing `throw`. Caught faults unwind to `catch`. An unhandled fault in a background task uses the tail `throw` already has: mark the task `task.failed`, `suspend` it, and `task.load` the next task. ARM Cortex-M and RV QEMU virt implementations are in place; CH32 RV targets remain out of scope.

ARM throws data MemManage violations, precise data BusFaults, and UsageFault unaligned/divide-by-zero causes. RV throws load/store access faults and data-address misalignment. Instruction fetch/access faults, ARM stacking/unstacking and imprecise bus faults, invalid-state/PC and coprocessor faults, generic HardFaults, and RV instruction-address faults and illegal instructions spin because they can indicate damaged exception, VM, or code state. ISR faults, an unhandled fault on the operator, and any second fault also spin.

## Current interrupt and throw machinery

Thread mode uses PSP as the Forth return stack. MSP is the ISR stack. `COLD` sets CONTROL.SPSEL.

`isrstub` in [arm/isr.s](../arm/isr.s) (PendSV and SysTick) saves `r4-r11, lr`, then on the task PSP saves MSP, `USER_HANDLER`, and `DEBUG_BREAK`. It zeros `USER_HANDLER` so an ISR `catch`/`throw` cannot unwind the interrupted task. `in-isr?` is a nesting count. `(exiti)` in [arm/words/exiti.s](../arm/words/exiti.s) restores that frame and exception-returns.

`throw` in [core/src/throw.f](../core/src/throw.f) already has two tails:

- A non-zero `handler` does `rp!` back to the `catch` frame and restores the data stack.
- An unhandled throw snapshots `trace.save` when `WANT_THROWTXT` is set. In an ISR it optionally does `isr# trap-` and leaves through `(exiti)`. In a background task it marks `task.failed`, `suspend`s, and `task.load`s the next task. On the operator it returns to the caller.

On Cortex-M targets, vectors 3..6 in [arm/vectors.s](../arm/vectors.s) point to `faulthandler`. It spins until the Forth VM is ready, and also spins for unsupported or unsafe fault contexts. Non-Cortex-M ARM builds retain their null fault handlers. QEMU virt RV synchronous exceptions enter through `isrstub` and `_trap_exception`; supported access and usage faults are injected into `throw`, while unsupported or unsafe contexts spin.

## Assembler entry, then throw

A Forth ISR is the wrong shape for a fault. `isrstub` zeros the task `USER_HANDLER` the caught path needs, and exception return re-executes the faulting instruction. `faulthandler` stays in assembler and transfers into `throw` with a register fixup plus `bx lr`. `throw` already distinguishes a caught frame from an unhandled background task, so the fault handler has no second tail.

## When to throw

`faulthandler` first checks the cell-sized `RAM_arm_fault_ready` gate. Until `WARM` sets it, the vector entry only spins; this keeps the extended path dormant during boot. It then injects `throw` when all of these hold:

- Exception return is thread mode using PSP (`LR` EXC_RETURN bits 3 and 2 set) and the stacked frame is the basic 8-word frame (EXC_RETURN bit 4 set, no FP extension). AmForth does not enable the FPU, so QEMU MPS2 stays on this frame.
- `in-isr?` is 0. A fault in handler mode, a Forth ISR, `isrstub`, or `(exiti)` spins.
- This entry is not already inside `faulthandler` (the cell-sized active flag). A second fault spins.
- Either `[UP, #USER_HANDLER]` is non-zero, or `UP` is not `RAM_TASK0`.

The last line covers an unhandled background task. [core/src/throw.f](../core/src/throw.f), when `handler` is 0 and `operator?` is false, marks the task `task.failed`, `suspend`s it, and `task.load`s the next task. `task.load` does not return to the faulting word. `task.save` and `trace.save` on that path use the same live `DSP`, PSP, `FIP`, and `UP` as the caught path. A fault in `@` or `c@` leaves `DSP` valid, which those words need. With no `catch` frame there is no `sp!` to repair the data stack.

Spin when `handler` is 0 and `UP == RAM_TASK0`. Unhandled `throw` on the operator does not switch tasks. `EXIT` resumes the colon word after the faulting primitive.

Also spin on an ISR or nested fault, an extended frame, and lockup. If a background task has `task.next` == 0, `throw` falls through the same way as the operator and the next fault hits the reentry flag. `trace.save` and the task switch stay inside `throw`. The fault handler does not call them.

```mermaid
flowchart TD
  fault[Fault vector] --> ready{VM ready?}
  ready -->|no| spin[spin]
  ready -->|yes| busy{already in handler?}
  busy -->|yes| spin[spin]
  busy -->|no| mode{thread mode PSP basic frame and in-isr is 0?}
  mode -->|no| spin
  mode -->|yes| who{catch frame or background task?}
  who -->|no| spin
  who -->|yes| inject[rewrite stacked PC and exception-return]
  inject --> throw[thread-mode stub enters THROW]
```

## Injection

`faulthandler` is a leaf. It uses `r0-r3` and then writes `TOS`, then `bx lr`.

1. Check `RAM_arm_fault_ready`; if it is not set, spin without entering the extended handler. Then set the cell-sized `RAM_arm_fault_active` reentry flag. Read `LR` and `in-isr?`. On a rejected case, branch to `.Lspin_fault` with the active flag still set.
2. Reject HFSR vector-table/debug events. `HFSR.FORCED` is accepted only alongside a supported CFSR cause. Map only these CFSR bits, then write-1-to-clear `CFSR` and `HFSR`:
   - MemManage `DACCVIOL`: `EMEM` (-272). `MMARVALID` is allowed only as accompanying address metadata.
   - BusFault `PRECISERR`: `EBUS` (-273). `BFARVALID` is allowed only as accompanying address metadata.
   - UsageFault `UNALIGNED` or `DIVBYZERO`: `EUSAGE` (-274)
   - Any other status bit, any combination with an unsupported cause, or no supported cause (including a generic HardFault): spin.
3. `EMEM`, `EBUS`, `EUSAGE`, and `EHARD` remain defined in [core/words/throwerr.s](../core/words/throwerr.s), but the ARM handler no longer throws `EHARD`. `throw` itself remains unchanged.
4. The hardware frame sits on PSP. Overwrite only the stacked PC (offset 24) with the Thumb address of `fault_to_throw`. Leave `r4-r11` as they were when the fault hit (`DSP`, `FIP`, `UP`, and the other callee-saved registers). Write the exception code into `TOS` (`r7`). `bx lr` pops the frame, returns to thread mode, and restores the pre-fault PSP, which is the Forth return stack.
5. `fault_to_throw` clears `RAM_arm_fault_active`, loads `FW` with `XT_THROW`, and branches to `DO_EXECUTE`.

On a caught throw, `rp!` discards the partial primitive and the extra `DO_COLON` frame, `sp!` restores the data stack saved by `catch`, and `n` is the fault code. On an unhandled background throw, the existing tail snapshots the trace, fails the task, and switches away.

Colon words and code words share this path. A colon body is data. The PC is in a code word or in `DO_NEXT`. For a fault that does not itself rewrite `DSP` or PSP, `FIP` still addresses the next XT and a `catch` frame below it is intact. `@` and `c@` of a bad address are that shape: `ldr` into `TOS` faults before `DSP` changes. A fault in the middle of `>r`, `rp!`, `sp!`, or a multi-register stack update is not detected. The following `throw` either reaches `catch` or double-faults into the spin.

## Startup and vectors

In [arm/words/cold.s](../arm/words/cold.s), under `CORTEXM == YES`, initialize the ready and reentry bytes and set `SHCSR` bits 16..18 (`MEMFAULTENA`, `BUSFAULTENA`, `USGFAULTENA`) so MemManage, BusFault, and UsageFault are taken directly. The hardware vector table is linked in flash and is not writable at runtime, so vectors 3..6 point to the gated `faulthandler` from reset. In [arm/words/warm.s](../arm/words/warm.s), clear the ready byte before `INIT_RAM` and set it only after initialization, just before `TURNKEY`. This gates the extended fault path during both cold boot and soft reset without relocating the hardware vector table.

[arm/mcu/pico2/vectors.s](../arm/mcu/pico2/vectors.s) keeps `fault_report`. `CORTEXM == NO` (QEMU virt, Linux) keeps the spin.

## Tests

`tests/fault.fr` exercises a precise bus fault on QEMU MPS2 with an aligned load from unmapped address `-4`. (`-1` is rejected by `@`'s alignment check before it reaches hardware.)

- A colon word under `catch` returns `EBUS`, and the following word still runs.
- The same `@` under `catch` returns the same code.
- `in-isr?` is 0 afterward.
- A background task with no `catch` around that `@` becomes `task.failed`, and the operator keeps running.
- `trace.stack` exposes the saved two-cell header; the test checks its throw-code cell is `-273` and its task-id field is `1`.

Spin paths are not part of `make tests`. They halt QEMU. ISR faults, an unhandled fault on the operator, ARM virt, and unsupported RV causes stay out of the test file.

## RV

The RV QEMU implementation follows the ARM policy: it keeps the existing `throw` paths, handles a fault only when a catch frame or an abandonable background task exists, and spins on ISR, operator-unhandled, nested, pre-ready, or unsupported contexts. The injection mechanism differs: RV rewrites the saved software trap frame and returns through `mret`; it has no Cortex-M hardware exception frame or EXC_RETURN value.

### RV trap context and injection

QEMU virt runs AmForth in M-mode. `isrstub` in [rv/isr.s](../rv/isr.s) saves the caller-saved registers and the AmForth VM registers on `ISR_stack`, records `mepc` and `mstatus`, and then dispatches synchronous exceptions to `_trap_exception`. The frame pointer is `s11`; the task return stack remains in `s5`. The saved `s1`..`s7` values include `FW` in `s1`, `FIP` in `s2`, `TOS` in `s3`, `DSP` in `s4`, and `UP` in `s6`. `_trap_restore` restores the frame and executes `mret`.

QEMU virt routes synchronous exceptions through `isrstub` before `_trap_exception`. In vectored `mtvec` mode, exceptions enter at the base address rather than at `base + 4*mcause`, so slot zero in [rv/mcu/qemu/vectors.s](../rv/mcu/qemu/vectors.s) now points to `isrstub`. Direct mode also points `mtvec` at `isrstub`. This saves the full frame before classification while preserving the interrupt-slot dispatch.

The QEMU virt implementation in [rv/isr.s](../rv/isr.s), [rv/mcu/qemu/qemu.startup](../rv/mcu/qemu/qemu.startup), and [rv/words/warm.s](../rv/words/warm.s) follows these steps:

1. Keep `_trap_exception` as the synchronous-exception dispatch point after the interrupted context is saved. Capture `mcause` in a frame slot if classification will clobber its CSR value; keep `mtval` available for diagnosis, but do not use it as the thrown value. Do not change the asynchronous interrupt save/dispatch path.
2. Add cell-sized `RAM_rv_fault_ready` and `RAM_rv_fault_active` flags, matching ARM's cell-sized boot and reentry flags. Clear readiness in `_start` before enabling trap handling, clear it again at the beginning of `WARM`, and set it only after VM initialization, immediately before `TURNKEY`. Until ready, `_trap_exception` remains on its spin path. Set the active flag before validating a fault; leave it set on rejected paths and clear it in `fault_to_throw` immediately before entering `throw`.
3. Accept only a synchronous exception from M-mode (`MPP == M`) with `IN_ISRQ_ram == 0` and no fault-handler reentry. The privilege check alone does not distinguish task code from M-mode ISR/trap code, so retain the Forth ISR nesting check and reject nested traps. Unsupported privilege/frame contexts spin.
4. Require either nonzero `USER_HANDLER(s6)` or `UP != RAM_TASK0`, exactly as on ARM. A caught fault may unwind through `catch`; an unhandled background-task fault uses the existing fail/suspend/task-load tail. Spin for an unhandled operator fault because `throw` would return to the faulting caller.
5. Map load/store access faults to `EBUS` (-273), and data-address-misaligned exceptions to `EUSAGE` (-274). Instruction-address misalignment, instruction access faults, illegal instructions, breakpoints, and other unsupported causes spin: they may signal a bad PC or corrupted code. Keep `EMEM` (-272) for a true memory-protection class if the target exposes one; otherwise do not force an RV cause into it. Add any RV-specific messages in [core/words/throwerr.s](../core/words/throwerr.s), using unused codes and documenting the mapping.
6. Put the selected code into the saved `s3` slot (offset 72 in the current frame) and replace `TF_MEPC(s11)` with the Thumb-free RV address of `fault_to_throw`. Keep saved `s2`/FIP, `s4`/DSP, and `s6`/UP intact. `_trap_restore` may be used because exception frames have `TF_CLAIM == 0`; its PLIC completion check skips the write, then it restores `mepc`, `mstatus`, all saved registers, pops the prior `s11`, and executes `mret`.
7. `fault_to_throw` resumes in M-mode with the exception code already in `s3`. Clear `RAM_rv_fault_active`, load `s1` with `XT_THROW`, and branch to `DO_EXECUTE`. Leave `throw` unchanged so catch recovery, trace capture, and background-task failure stay in the shared Forth path.

The frame layout in `qemu.startup` is shared with [rv/words/exiti.s](../rv/words/exiti.s). Any new saved slots must update `TF_SIZE` and remain consistent in both files. Store the flags in aligned RAM outside task user areas; do not borrow a VM register or overwrite a task return stack. The existing `trace.stack` Forth word exposes the saved two-cell trace header when `WANT_THROWTXT` is enabled.

### RV targets and tests

The implementation is scoped to QEMU virt. The CH32 targets use separate trap entries in [rv/mcu/ch32v307](../rv/mcu/ch32v307); port the same policy only after reconciling their entry, save, and return conventions. Do not route CH32 traps through the QEMU frame code by assumption.

Add an RV-specific branch to `tests/fault.fr` or a target-specific companion and include it only for QEMU virt. Use a word-aligned unmapped address for `@` so the test reaches a hardware access fault rather than a Forth alignment check. Verify a caught colon-word fault and direct `@` return `EBUS`, that the next operator word runs, and `in-isr?` returns to zero. Then fault an uncaught background task and assert `task.failed?`, that the operator continues, `trace.stack @` is `-273`, and the saved task-id field identifies that task. This mirrors the ARM test without capturing `trace.bt` output.

Keep spin cases out of automated tests because they halt QEMU: pre-ready faults, nested or ISR faults, unhandled operator faults, breakpoints, unsupported causes, and the newly rejected RV instruction faults. RV does not need ARM's PSP/basic-frame/FP checks; its equivalent guards are readiness, saved M-mode privilege, Forth ISR nesting, and non-reentry.

## Implementation checklist

- [core/words/throwerr.s](../core/words/throwerr.s): implemented `EMEM` -272, `EBUS` -273, `EUSAGE` -274, `EHARD` -275.
- [arm/isr.s](../arm/isr.s): implemented `faulthandler`, cell-sized ready/reentry flags, a conservative CFSR/HFSR cause filter, stacked-PC rewrite, and `fault_to_throw`; unsupported or unsafe causes spin.
- [arm/vectors.s](../arm/vectors.s): vectors 3..6 point at the gated `faulthandler` on Cortex-M.
- [arm/words/cold.s](../arm/words/cold.s), [arm/words/warm.s](../arm/words/warm.s): implemented guard initialization and WARM readiness gating; hardware vectors remain in flash.
- [core/src/mtask.f](../core/src/mtask.f), [core/words/mtask-common.s](../core/words/mtask-common.s): `trace.stack` returns the address of the saved throw-code/header cells when `WANT_THROWTXT` is enabled.
- [tests/fault.fr](../tests/fault.fr): checks caught loads, background-task failure, and the saved trace code/task-id cells directly on QEMU MPS2.
- [rv/isr.s](../rv/isr.s), [rv/mcu/qemu/qemu.startup](../rv/mcu/qemu/qemu.startup), [rv/mcu/qemu/vectors.s](../rv/mcu/qemu/vectors.s), [rv/words/warm.s](../rv/words/warm.s): implemented QEMU virt exception routing, readiness/reentry guards, data-fault cause mapping, saved-frame injection, and the `fault_to_throw` path; instruction-fetch/address faults and illegal instructions spin.
- [tests/fault.fr](../tests/fault.fr), [tests/tests.frt](../tests/tests.frt): included the caught access fault and background-task failure checks with direct `trace.stack` header assertions for MPS2 and RV QEMU virt.
