# Default AmForth 32-bit configuration
# MCUs should import this and override as needed

# Fundamentals
# Note: .global is needed to allow linker to use the constant.

.equ cellsize, 4
.global cellsize

# RAMLO areas

.equ ram_vector_size, 256*cellsize
.global ram_vector_size

.equ isr_stack_size, 256*cellsize
.global isr_stack_size

.equ datastack_size, 40 * cellsize
.global datastack_size

.equ returnstack_size, 40 * cellsize
.global returnstack_size

.equ leavestack_size, 8 * cellsize
.global leavestack_size

.equ refill_buf_size, 96
.global refill_buf_size

# pictured numeric output buffer (<# ... #>), one in each task block
# (feature/userhld): Forth 2012 asks for at least 2n+2 characters for n-bit
# cells; 68 = 2*32+2 rounded up to a cell. A target may override it (a
# multiple of cellsize).
.equ hold_size, 68
.global hold_size

# RAMHI areas

.equ rampool_size, 4096*2
.global rampool_size


/* C stack size */
.equ __stack_size, 2048
.global __stack_size

/* 
    Flash parameters

    Ideally all of these parameters would be defined along with other memory region parameters in the linker file,
    but some of them are needed at assembly time, so linker file location won't do.

    The defaults here are somewhat arbitrary configuration that can be used for
    faux RAM flash (usually QEMU emulated), most MCUs will need to override these in their config.inc.
 */

.equ flash_page, 1*1024
.global flash_page
.equ flash_cell, 4
.global flash_cell
.equ flash_erased, 0x00000000 /* a word in erased flash */
.global flash_erased

/*
    RA_FLASH

    Unlike other cores, RA4 flash controller does not allow rewriting flash cells at all.
    Consequently we cannot go back and patch jump targets when compiling flow words into flash.
    Moreover the RA4 flash_cell is 8 bytes, which is more than cellsize.
    To work around this, when RA_FLASH symbol is defined, we will align and allocate full flash_cell for the jump targets,
    and pad with XT_NOPs as needed.
    NOTE: It doesn't matter what value is the symbol given, what matters is that it is defined (do not define it as a NO!)

    See core/words/g-mark.s and core/words/qnop.s.
*/


# Multitasking
# TASKN 2..

.set TASKN , 4
.global TASKN

# Harts (cores) running AmForth: 1, or more on a multi-core MCU. TASKNH:
# the tasks of each hart above 0, numbered on from hart 0's in the same
# task array (core/amforth32.s). HARTN 1 allocates nothing more. Both can
# also come from the make line (HARTN=2 TASKNH=1 make all).
.ifndef HARTN
.set HARTN , 1
.endif
.global HARTN
.ifndef TASKNH
.set TASKNH , 0
.endif
.global TASKNH
# HARTN > 1: warm starts Forth on every hart above 0 (harts.start). A
# target turns it off while its harts may not run from flash yet (the
# RP2350 did, until its flash words parked the other harts).
.equ WANT_HARTS_START, YES

# Hart block: the state one hart keeps for itself (core/amforth32.s puts
# one per hart in HARTS; HART_BLOCK in rv/macros.inc, arm/macros.inc finds
# it). Here, not with the RAM: a start-up file uses the fields before
# core/amforth32.s. Fields are only appended, inside hart_size, so the
# layout never moves.
.equ HART_ISR_TOP      , 0 * cellsize  /* top of its ISR stack (RV s11, Arm MSP) */
.equ HART_SP_TOP       , 1 * cellsize  /* top of its C stack (sp) */
.equ HART_UP0          , 2 * cellsize  /* its first task's user area */
.equ HART_INISR        , 3 * cellsize  /* in-isr?: its Forth handlers running */
.equ HART_FAULT_READY  , 4 * cellsize  /* rv/isr.s: fault THROW allowed */
.equ HART_FAULT_ACTIVE , 5 * cellsize  /* rv/isr.s: a fault being thrown */
.equ HART_MTVEC        , 6 * cellsize  /* its trap entry (hart 0's) */
.equ HART_GO           , 7 * cellsize  /* launch: its entry, 0 = wait */
.equ HART_STARTED      , 8 * cellsize  /* true once it runs (hart?) */
.equ HART_ALIVE        , 9 * cellsize  /* hart_idle counts here */
.equ HART_RUN          , 10 * cellsize /* hart_idle calls this code, 0 = none */
.equ HART_WAKES        , 11 * cellsize /* hart_idle counts its wakes here */
.equ HART_IN_LOCK      , 12 * cellsize /* inbox: senders take this lock */
.equ HART_IN_HEAD      , 13 * cellsize /* inbox: cells taken, the receiver's */
.equ HART_IN_TAIL      , 14 * cellsize /* inbox: cells put, the senders' */
.equ HART_IN_SLOTS     , 15 * cellsize /* inbox: HART_IN_SIZE cells */
.equ HART_IN_SIZE      , 4             /* inbox depth, a power of 2 */
.equ HART_PARK         , 19 * cellsize /* hart.park: true asks it to park */
.equ HART_PARKED       , 20 * cellsize /* hart_park: true while parked */
.equ HART_FORTH        , 21 * cellsize /* true once it runs Forth (hart.start) */
.equ HART_ERROR        , 22 * cellsize /* hart.serve: the last job's throw */
.equ HART_CALL_LOCK    , 23 * cellsize /* hart.call: one call at a time */
.equ HART_CALL_XT      , 24 * cellsize /* hart.call: the xt to run */
.equ HART_CALL_DONE    , 25 * cellsize /* hart.call: true once it has run */
.equ HART_CALL_ERROR   , 26 * cellsize /* hart.call: its throw, 0 = none */
.equ HART_JOB          , 27 * cellsize /* hart.serve: the xt it runs, 0 = none */
.equ HART_STOP         , 28 * cellsize /* -hart: true asks it to stop at a pause */
.equ HART_STOPPED      , 29 * cellsize /* mtpause: true while it is stopped */
.equ HART_UP           , 30 * cellsize /* mtpause: the UP of the task it runs */
.equ hart_size         , 32 * cellsize /* room for the fields still to come */

# Feature flags

.equ YES , 1
.equ NO  , 0

# Record recognizer type 

.equ WANT_RECORD , YES

# Cortex M default should be yes

.equ CORTEXM , YES

# Optional Forth word groups

.equ WANT_FLOAT , NO

.equ WANT_DEBUGGER, NO
.equ WANT_TRANSPILER, NO
# prompt line editing and history (core/src/hist.tpf)
.equ WANT_HIST, NO

.equ WANT_CASE         , YES
.equ WANT_MATCH        , YES
.equ WANT_FORNEXT      , NO
.equ WANT_SEE          , NO
.equ WANT_CODE         , NO
.equ WANT_TABLE        , NO
.equ WANT_SYNONYM      , YES
.equ WANT_THROWTXT     , YES

# Other configuration parameters

# This can also be enabled with an environment variable with the same name
.equ WANT_IGNORECASE, YES
