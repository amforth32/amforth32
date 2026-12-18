# ARM fault handler

A Cortex-M hardware fault in a task becomes `throw` of a code that names the fault. The fault entry is a short assembler leaf. It exception-returns into the existing `throw`. Caught faults unwind to `catch`. An unhandled fault in a background task uses the tail `throw` already has: mark the task `task.failed`, `suspend` it, and `task.load` the next task. The ARM implementation is in place; the RV section below remains a plan.

ISR faults, an unhandled fault on the operator, and any second fault spin in `faulthandler`. RV exceptions stay a spin for a later pass.

## Current interrupt and throw machinery

Thread mode uses PSP as the Forth return stack. MSP is the ISR stack. `COLD` sets CONTROL.SPSEL.

`isrstub` in [arm/isr.s](../arm/isr.s) (PendSV and SysTick) saves `r4-r11, lr`, then on the task PSP saves MSP, `USER_HANDLER`, and `DEBUG_BREAK`. It zeros `USER_HANDLER` so an ISR `catch`/`throw` cannot unwind the interrupted task. `in-isr?` is a nesting count. `(exiti)` in [arm/words/exiti.s](../arm/words/exiti.s) restores that frame and exception-returns.

`throw` in [core/src/throw.f](../core/src/throw.f) already has two tails:

- A non-zero `handler` does `rp!` back to the `catch` frame and restores the data stack.
- An unhandled throw snapshots `trace.save` when `WANT_THROWTXT` is set. In an ISR it optionally does `isr# trap-` and leaves through `(exiti)`. In a background task it marks `task.failed`, `suspend`s, and `task.load`s the next task. On the operator it returns to the caller.

On Cortex-M targets, vectors 3..6 in [arm/vectors.s](../arm/vectors.s) point to `faulthandler`. It spins until the Forth VM is ready, and also spins for unsupported or unsafe fault contexts. Non-Cortex-M ARM builds retain their null fault handlers. RV exceptions spin in `_trap_exception`.

## Assembler entry, then throw

A Forth ISR is the wrong shape for a fault. `isrstub` zeros the task `USER_HANDLER` the caught path needs, and exception return re-executes the faulting instruction. `faulthandler` stays in assembler and transfers into `throw` with a register fixup plus `bx lr`. `throw` already distinguishes a caught frame from an unhandled background task, so the fault handler has no second tail.

## When to throw

`faulthandler` first checks the one-byte `RAM_arm_fault_ready` gate. Until `WARM` sets it, the vector entry only spins; this keeps the extended path dormant during boot. It then injects `throw` when all of these hold:

- Exception return is thread mode using PSP (`LR` EXC_RETURN bits 3 and 2 set) and the stacked frame is the basic 8-word frame (EXC_RETURN bit 4 set, no FP extension). AmForth does not enable the FPU, so QEMU MPS2 stays on this frame.
- `in-isr?` is 0. A fault in handler mode, a Forth ISR, `isrstub`, or `(exiti)` spins.
- This entry is not already inside `faulthandler` (a byte flag). A second fault spins.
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

1. Check `RAM_arm_fault_ready`; if it is not set, spin without entering the extended handler. Then set the one-byte `RAM_arm_fault_active` reentry flag. Read `LR` and `in-isr?`. On a rejected case, branch to `.Lspin_fault` with the active flag still set.
2. Map `ARM_CFSR` at `0xE000ED28` ([arm/system-m.s](../arm/system-m.s)) to one code, then write-1-to-clear `CFSR` and `HFSR`:
   - MemManage byte nonzero: `EMEM` (-272)
   - else BusFault byte nonzero: `EBUS` (-273)
   - else UsageFault halfword nonzero: `EUSAGE` (-274)
   - else: `EHARD` (-275)
3. The names `EMEM`, `EBUS`, `EUSAGE`, and `EHARD` are defined in [core/words/throwerr.s](../core/words/throwerr.s) as -272 through -275, so `throw` text and `trace.bt` can name them. `throw` itself remains unchanged.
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

Spin paths are not part of `make tests`. They halt QEMU. ISR faults, an unhandled fault on the operator, virt, and RV stay out of the test file.

## RV

The RV equivalent uses the same policy, but injects `throw` through the software trap frame rather than a hardware exception frame. `isrstub` in [rv/isr.s](../rv/isr.s) saves all caller-saved registers and the AmForth VM registers on `ISR_stack`, records `mepc` and `mstatus`, then dispatches synchronous exceptions to `_trap_exception`. The frame pointer is `s11`; the interrupted task's return stack is still `s5`. RV exceptions remain a spin until this pass is implemented.

### RV trap context and injection

The RV target runs AmForth in M-mode. A synchronous exception from a Forth task arrives directly at `mtvec`; it does not pass through the interrupt path that increments `IN_ISRQ_ram` or isolates `USER_HANDLER`. The frame saved by `isrstub` therefore contains the live `s1`..`s7` VM state, including the `DSP` in `s4`, `FIP` in `s2`, `TOS` in `s3`, and `UP` in `s6`. `TF_MEPC` and `TF_MSTATUS` hold the interrupted PC and status. `s11` points at this frame until `_trap_restore` restores it and executes `mret`.

Implement the following in `rv/isr.s` and `rv/mcu/qemu/qemu.startup`:

1. Keep `_trap_exception` as the exception dispatch point, after `isrstub` has captured the interrupted registers. Add frame slots/constants for `mcause` and `mtval` if needed for classification and diagnosis; currently they are left live in CSRs for GDB and are not saved in the frame. Do not change the asynchronous interrupt path.
2. Add an RV reentry byte/word flag. Set it before inspecting a fault and spin with it set on rejection. A nested exception will create a nested frame (using the interrupt-entry nesting logic) and must hit the flag and spin rather than trying to throw from corrupted state.
3. Accept only synchronous exceptions whose saved `mstatus.MPP` says the interrupted context was M-mode, with `IN_ISRQ_ram == 0`. Since this code runs on the M-mode task path, an exception during a Forth ISR, while `isrstub`/`(exiti)` is operating, or in another trap handler must spin. Do not infer ISR context only from `mstatus`: use the Forth nesting count as well.
4. Require either nonzero `USER_HANDLER(s6)` or `UP != RAM_TASK0`. If there is no catch frame on the operator task, spin: unhandled `throw` returns to its caller and would resume the faulting colon word. With a background task, the existing unhandled-throw tail marks it failed and switches to the next task.
5. Map `mcause` to the fault throw code. Use distinct codes for instruction-address-misaligned/access-fault, illegal instruction, breakpoint, load-address-misaligned/access-fault, and store/AMO-address-misaligned/access-fault, or explicitly group these into documented classes. Use `mtval` only for diagnostics; it is not the thrown value. Add matching named constants and strings in [core/words/throwerr.s](../core/words/throwerr.s), shared with ARM where meanings match. Clear the reentry flag only in the thread-mode `fault_to_throw` stub immediately before entering `throw`.
6. Write the chosen exception code into the saved `s3` slot (offset 72 in the current frame) and replace `TF_MEPC(s11)` with `fault_to_throw`. Keep the saved `s1`..`s7` values otherwise intact: in particular, `s4`/DSP and `s2`/FIP must still describe the interrupted Forth state. Do not use `_trap_restore` as-is without checking its PLIC completion logic; exceptions have claim 0, so that path is safe, and it restores `mepc`, `mstatus`, all saved registers, pops the original `s11`, and executes `mret`.
7. `fault_to_throw` runs after the interrupted register context is restored, with the exception code now in `s3`. Clear the guard, load `s1` with `XT_THROW`, and branch to `DO_EXECUTE`, matching the ARM `fault_to_throw` contract. Leave `throw` unchanged so caught faults unwind through the existing handler and unhandled background faults use the existing task-failure path.

The frame layout in [rv/mcu/qemu/qemu.startup](../rv/mcu/qemu/qemu.startup) is shared with [rv/words/exiti.s](../rv/words/exiti.s). Any added slots must update `TF_SIZE` and remain consistent with the offsets used by both files. Reserve storage for the reentry flag in an existing target-appropriate RAM location or add an explicit initialized/zeroed symbol; do not borrow a live VM register or overwrite the interrupted task's return stack.

### RV startup, targets, and tests

QEMU virt uses vectored `mtvec`, but exceptions have cause codes rather than interrupt codes and are routed through the exception path in `isrstub`; they do not use `rv/mcu/qemu/vectors.s`'s interrupt slots. Keep interrupt-vector entries unchanged. The CH32 targets use their own startup/trap implementations in `rv/mcu/ch32v307/*.startup`; this plan initially targets the generic RV path and QEMU virt. Do not point CH32 startup at the QEMU `isrstub` without separately reconciling its frame and trap conventions.

Add the RV case to `tests/fault.fr` or a target-specific companion and run it from `rv/mcu/qemu` with the standard ignore-case setup. Prefer a precise load access fault from `@` or `c@` at an address outside QEMU virt's mapped RAM and flash. Verify:

- A colon word fault under `catch` returns the expected RV load-fault code and the following word runs.
- A direct `@` under `catch` returns the same code.
- `in-isr?` is zero afterward and the reentry guard is clear.
- A background task fault without `catch` marks that task failed while the operator continues.

Keep spin cases out of the automated test file because they halt QEMU: nested faults, ISR faults, operator faults without `catch`, and unsupported or unclassified exceptions. RV does not have the ARM Cortex-M basic/extended frame distinction; its guard checks are the saved privilege mode, Forth ISR nesting, and non-reentry.

## Implementation checklist

- [core/words/throwerr.s](../core/words/throwerr.s): implemented `EMEM` -272, `EBUS` -273, `EUSAGE` -274, `EHARD` -275.
- [arm/isr.s](../arm/isr.s): implemented `faulthandler`, one-byte ready/reentry flags, CFSR map, stacked-PC rewrite, and `fault_to_throw`.
- [arm/vectors.s](../arm/vectors.s): vectors 3..6 point at the gated `faulthandler` on Cortex-M.
- [arm/words/cold.s](../arm/words/cold.s), [arm/words/warm.s](../arm/words/warm.s): implemented guard initialization and WARM readiness gating; hardware vectors remain in flash.
- [core/src/mtask.f](../core/src/mtask.f), [core/words/mtask-common.s](../core/words/mtask-common.s): `trace.stack` returns the address of the saved throw-code/header cells when `WANT_THROWTXT` is enabled.
- [tests/fault.fr](../tests/fault.fr): checks caught loads, background-task failure, and the saved trace code/task-id cells directly on QEMU MPS2.
- [rv/isr.s](../rv/isr.s): classify synchronous exceptions after context save, guard reentry/ISR/operator paths, inject the code through saved `s3` and `TF_MEPC`, and enter `throw` via `fault_to_throw`.
- [rv/mcu/qemu/qemu.startup](../rv/mcu/qemu/qemu.startup), [rv/words/exiti.s](../rv/words/exiti.s): keep trap-frame offsets and restore behavior aligned if frame slots are added.
- [tests/fault.fr](../tests/fault.fr) or an RV companion: caught load fault and failed background-task cases on QEMU virt.
