# This file contains steps that are executed early in the assembly structure,
# before words definitions are compiled.
# Code here should pertain to general AmForth32 architecture only.

# Allocate core system RAM areas: interrupt vector/stack and task areas (stacks, tib, user areas, ...)

# Local symbols
.eqv pad, 4 

RAMALLOT ram_vector, ram_vector_size, pad
RAMALLOT ISR_stack, isr_stack_size, pad

# Hart block: the state one hart keeps for itself. HARTS holds one block
# per hart, hart h's at HARTS + h * hart_size, found by HART_BLOCK
# (rv/macros.inc, arm/macros.inc). Fields are only appended, inside
# hart_size, so the layout never moves.
.equ HART_ISR_TOP , 0 * cellsize   /* top of its ISR stack (RV s11, Arm MSP) */
.equ HART_SP_TOP  , 1 * cellsize   /* top of its C stack (sp) */
.equ HART_UP0     , 2 * cellsize   /* its first task's user area */
.equ hart_size    , 16 * cellsize  /* room for the fields still to come */

# Harts 1 to HARTN-1: their ISR stacks and C stacks, one after another
# (hart h's top at the base + h * size), and the hart blocks; below TASK0:
# rv/isr.s needs every task's return stack above its hart's ISR stack. A C
# stack top goes into HART_SP_TOP rounded down to 16 (stage 5); a .balign
# here would hide the distances from the assembler's checks. Hart 0 keeps
# ISR_stack and the C stack (.stack in the linker script).
.if HARTN < 2 && TASKNH > 0
.error "TASKNH tasks need HARTN 2 or more"
.endif
.if HARTN > 1
RAMALLOT ISRH_stack , (HARTN - 1) * isr_stack_size , pad
RAMALLOT CSTACKH    , (HARTN - 1) * __stack_size   , pad
RAMALLOT HARTS      , HARTN * hart_size            , pad
.endif

# DO_TASK allocates RAM for task number i. One array for all harts:
# tasks 0 to TASKN-1 are hart 0's, then TASKNH for each hart h above 0,
# from TASKN + (h-1) * TASKNH (task@ and task# span them all).
.macro DO_TASK i
    .section amramlo
    .set RAM_TASK\i\() , . /* TASK area start  */
    RAMALLOT TASK\i\()_userarea    , userarea_size    , pad
    RAMALLOT TASK\i\()_refill_buf  , refill_buf_size  , pad  
    RAMALLOT TASK\i\()_returnstack , returnstack_size , pad
    RAMALLOT TASK\i\()_datastack   , datastack_size   , pad
    RAMALLOT TASK\i\()_leavestack  , leavestack_size  , pad
    RAMALLOT TASK\i\()_hold_buf    , hold_size        , pad
    .if WANT_DEBUGGER == YES
    RAMALLOT TASK\i\()_debug_buf   , refill_buf_size  , pad
    .endif
    .section amforth
.endm

.altmacro
.set i, 0
.rept TASKN + (HARTN - 1) * TASKNH
    DO_TASK %i
    .set i, i+1
.endr
.noaltmacro

.equ TASK_BLOCK_SIZE , RAM_TASK1 - RAM_TASK0

# area offsets from UP
.equ USER_TIB, userarea_size + pad
.equ USER_RSTK, USER_TIB + refill_buf_size + pad
.equ USER_RP0, USER_RSTK + returnstack_size
.equ USER_DSTK, USER_RP0 + pad
.equ USER_SP0, USER_DSTK + datastack_size
.equ USER_LSTK, USER_SP0 + pad
.equ USER_LP0, USER_LSTK + leavestack_size
# hold buffer: pictured numeric output, digits grow down from USER_HLD0
.equ USER_HOLD, USER_LP0 + pad
.equ USER_HLD0, USER_HOLD + hold_size
.if hold_size % cellsize
.error "hold_size must be a multiple of cellsize"
.endif
.if WANT_DEBUGGER == YES
.equ USER_DEBUG_TIB, USER_HLD0 + pad
.endif

.if WANT_THROWTXT == YES
# shared post-mortem return-stack snapshot: 2-word header + returnstack_size
.equ trace_header_size, 2 * cellsize
RAMALLOT trace_stack, returnstack_size + trace_header_size, pad
.endif

# UP block of ISR task (TASKN)
.equ RAM_ISR_UP, RAM_TASK0 + TASK_BLOCK_SIZE * (TASKN-1)


# EXCEPTION CODES

# Standard Exceptions
# https://forth-standard.org/standard/exception (Table 9.1)
.include "words/throwerr.s"
