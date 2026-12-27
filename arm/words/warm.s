# SPDX-License-Identifier: GPL-3.0-only
COLON "warm", WARM /* ( -- ) high level part of the boot sequence, VM is running */
/* This is the high level part of the boot sequence with the VM already running.
  After initializations calls TURNKEY and if TURNKEY returns calls QUIT
  to enter the endless outer interpreter loop.
  When called from within forth it is the equivalent of a soft RESET.

  MCUs may override this to inject additional initialization at specific points
*/

  /* disable interrupts */
  .word XT_MINUSINT

.if CORTEXM == YES
  .word XT_ARMFAULTSNOTREADY
.endif

  /* initialize values and defers to their defaults */
  .word XT_INIT_RAM

.if CORTEXM == YES
  /* ms.s uses systick on Cortex-M targets by default */
  .word XT_SYSTICK_INIT
.endif

.if WANT_DEBUGGER == YES
  /* initialize debugger to disabled state,
    needs UP initialized so after INIT_RAM! */
  .word XT_MINUSDEBUG
.endif

.if WANT_TRANSPILER == YES
  /* initialize transpiler to disabled state */
  .word XT_MINUSTPILE
.endif

  /* initialize pvalue system */
  .word XT_QFIRST_BOOT, XT_DOCONDBRANCH, 1f
    .word XT_PVARENA1, XT_DOTO, XT_PVARENA, XT_PV_RESET_HARD
    .word XT_DOBRANCH, 2f 
1: /* else */
   .word XT_PV_INIT
2:
  /* values and defers compiled into flash: init-ram above ran before
     pv.init and saw only the core's words */
  .word XT_INITMINUSFLASH
  /* check and mark first-boot done */
  .word XT_QFIRST_BOOT, XT_DOCONDBRANCH, 1f
    .word XT_FIRST_BOOT_DONE
1:
  /* find the end of the used flash and set DP;
    do it after first-boot-done so that the first-boot page is erased already */
  .word XT_INIT_DP_FLASH

.if CORTEXM == YES
  /* Fault vectors may enter THROW only once the VM is fully initialized. */
  .word XT_ARMFAULTSREADY
.endif

.if HARTN > 1
  /* every hart above 0 runs Forth, in hart.serve, before turnkey */
  .word XT_HARTSDOTSTART
.endif

  .word XT_LBRACKET   
  .word XT_TURNKEY    
  .word XT_QUIT       
  .word XT_EXIT       
END WARM
