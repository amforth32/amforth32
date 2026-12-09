# RISC-V

RISC-V implementation of AmForth aims at `rv32im` targets.

# Register Usage

AmForth requires several registers for its operation. These registers are specifically mapped to registers that are `callee-saved` based on the calling convention.

AmForth Register             |  RISC-V Register
---------------------------- | -------------
FW: Word Pointer             | S1
FIP: Instruction Pointer     | S2
TOS: Top of Stack            | S3
DSP: Data Stack Pointer      | S4
RSP: Return Stack Pointer    | S5
UP: User Pointer             | S6
DEBUG: debugger support (*)  | S7
trap frame pointer (**)      | S11

(*) only used if WANT_DEBUGGER == YES but always a reserved VM register
(**) reserved for the interrupt code

## Scratch registers in code words

Code words use the temporaries `T0`-`T6` for scratch. Nothing is kept in
them between words, and the interrupt entry saves them (in software or in
hardware, depending on the target), so a code word uses them without
saving them.

`A0`-`A7` are caller-saved too and also saved on interrupt, but they are
kept for what the ABI meant them for: arguments and results of real calls
(C functions) and the interrupt code that saves the whole register
context. The one exception is `DO_NEXT` (`rv/interpreter.s`), which jumps
through `A0`.

Do not use `S` registers as scratch: `S1`-`S7` are the VM registers above,
and `S8`-`S11` are used by the interrupt code.

RISC-V (ilp32) calling convention:
* A0-A7 (Argument/Scratch Registers): Caller-saved. Pass arguments to subroutines and return results.
* T0-T6 (Temporary Registers): Caller-saved.
* S1-S11 (Local Variables): Callee-saved.
* FP (S0 - Frame Pointer): Current stack frame (local stack allocated variables)
* ZERO (X0 - Zero): Hardwired to zero
* RA (X1 - Return Address): Return address from a subroutine.
* SP (X2 - Stack Pointer): Points to the current top of the stack.
* GP (X3 - Global Pointer): Global variable access
* TP (X4 - Thread Pointer): Thread-local variable access
* PC (Program Counter): Current instruction
