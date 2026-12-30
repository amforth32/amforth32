
.include "core/macros.inc"

@ register usage
@ temporary volatile r0, r1, r2, r3
@ temporary callee-saved r4, r5
DEBUG   .req r6 @ used when WANT_DEBUGGER == YES
TOS     .req r7
DSP     .req r8
FW      .req r9
FIP     .req r10
UP      .req r11

@ default register mapping
@ ip .req r12 @ may be used by linker veneer for long jumps
@ sp .req r13
@ lr .req r14
@ pc .req r15

.macro NEXT
    b DO_NEXT
    .ltorg
.endm

.macro savetos @ Push TOS on Datastack - a common, often used factor.
    str TOS, [DSP, #-4]!
.endm

.macro loadtos
    ldr TOS, [DSP], #4
.endm

// push register to the data stack (n2 n1 -- n2 n1 reg)
.macro pushtos register
  savetos
  mov TOS, \register
.endm

// pop register from data stack (n2 n1 reg -- n2 n1)
.macro poptos register
  mov \register, TOS
  loadtos
.endm

// push register under TOS, leave TOS as is (n2 n1 -- n2 reg n1)
.macro pushnos register
  str \register, [DSP, #-4]!
.endm

// pop nos into register, leave TOS as is (n2 reg n1 -- n2 n1)
.macro popnos register
  ldr \register, [DSP], #4
.endm

// load loop index from user block
.macro loadindex register
  ldr \register, [up, USER_LOOP_INDEX]
.endm

// store loop index in user block
.macro storeindex register
  str \register, [up, USER_LOOP_INDEX]
.endm

// load loop limit from user block
.macro loadlimit register
  ldr \register, [up, USER_LOOP_LIMIT]
.endm

// store loop limit in user block
.macro storelimit register
  str \register, [up, USER_LOOP_LIMIT]
.endm


.macro throw exception
  savetos               /* for good order        */
  ldr TOS, =\exception   /* load exception number */
  ldr FW, =XT_THROW  /* load XT of THROW to W reg */
  b DO_EXECUTE          /* execute via ITC VM    */
.endm

/* We need to set the thumb bit on the PFA_ symbol of code words (headfull and headless),
  so that the inner interpreter can bx to it without tripping over ARM interworking
*/

.macro CODEWORD Name, Label
    HEADERNOPFA Flag_none, "\Name", \Label, PFA_\Label
.thumb_func
PFA_\Label: 
.endm

.macro NOCODE Name, Label
  NOHEADERNOPFA Flag_none, "\Name", \Label, PFA_\Label
.thumb_func
PFA_\Label: 
.endm

.macro STARTDICT
  STARTDICTNOPFA
.thumb_func
PFA_NOP:
        NEXT 
.endm

@ ================================
@ ARM Wordlist Entry
@ different types
@ ================================

.macro ARM_COLON Name, Label
    ARCH_HEADER Flag_none, "\Name", \Label, DOCOLON
.endm

.macro ARM_CONSTANT Name, Label, NUM
    ARCH_HEADER Flag_none, "\Name", \Label, PFA_DOVARIABLE
    .word \NUM
.endm


@ ==================================
@ Debug Macro. Not used in production
@ ==================================
.macro SEMIT register
.ifdef DEBUG
   push {r0}
0: 
   ldr r0, =UARTFR
   ldr r0, [r0]
   ands r0, #TXFF
   bne 0b

   ldr r0, =UARTDR
   str \register, [r0]
   pop {r0}
.endif
.endm

.macro RAMAFILL name, char
/* fill [RAM_lower_name..RAM_upper_name) with char */
    ldr r0, =RAM_lower_\name
    ldr r1, =RAM_upper_\name
    movs r2, #\char
1:  strb r2, [r0], #1
    cmp  r0, r1
    blo  1b
.endm

# HART_BLOCK reg, tmp: this hart's block (core/amforth32.s: in HARTS)
# into reg, tmp is used. The Cortex-M has no scratch register like RV's
# mscratch. A target gives HART_CPUID, the address of a register that
# reads 0, 1 ... on each core (the an521: CPU_IDENTITY; the RP2350: SIO
# CPUID), read once, in arm_reset. hart_entry then keeps h * 8 in the
# M33's MSPLIM, a core register: a stack limit near 0 that never trips
# (hart 0's resets to 0). HART_BLOCK reads MSPLIM, not the device: under
# QEMU a device read takes the global lock (snag 99).
# HARTS + MSPLIM * 16 (hart_size 128). Only for HARTN > 1.
.if HARTN > 1
.ifndef HART_CPUID
.error "HARTN > 1: this target has no HART_CPUID (multi-core.md)"
.endif
.if hart_size != 128
.error "HART_BLOCK: the shift below is for a hart_size of 128"
.endif
.endif
# MRS_MSPLIM reg / MSR_MSPLIM reg: the M33's MSPLIM (SYSm $0A). Encoded:
# the assembler is set for the M4 (amforth.s), which has no MSPLIM.
.macro MRS_MSPLIM reg
.ifc \reg,r0
    .inst.w 0xF3EF800A
.else
.ifc \reg,r1
    .inst.w 0xF3EF810A
.else
.ifc \reg,r2
    .inst.w 0xF3EF820A
.else
.error "MRS_MSPLIM: r0, r1 or r2"
.endif
.endif
.endif
.endm

.macro MSR_MSPLIM reg
.ifc \reg,r1
    .inst.w 0xF381880A
.else
.error "MSR_MSPLIM: r1"
.endif
.endm

.macro HART_BLOCK reg, tmp
    MRS_MSPLIM \reg                @ h * 8
    ldr \tmp, =RAM_lower_HARTS
    add \reg, \tmp, \reg, lsl #4
.endm

# HART_VAR reg, tmp, field, global: the address of a per-hart variable
# into reg: the field of this hart's block with HARTN > 1 (tmp is used),
# else the one global (the code and bytes of a one-hart build stay as
# they were).
.macro HART_VAR reg, tmp, field, global
.if HARTN > 1
    HART_BLOCK \reg, \tmp
    add \reg, \reg, #\field
.else
    ldr \reg, =\global
.endif
.endm

# HART_OPERATOR reg, tmp: the first task of this hart, the operator of its
# ring, into reg: its HART_UP0 with HARTN > 1, else TASK0.
.macro HART_OPERATOR reg, tmp
.if HARTN > 1
    HART_BLOCK \reg, \tmp
    ldr \reg, [\reg, #HART_UP0]
.else
    ldr \reg, =RAM_TASK0
.endif
.endm
