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

  /* Keep exception faults on the spin path while WARM resets VM state. */
  .word XT_RVFAULTSNOTREADY

  /* initialize values and defers to their defaults */
  .word XT_INIT_RAM

  /* trap slots stay 0 (cleared in startup): no handler.
     trap! refuses 0 and irq.on refuses an empty slot */

.if WANT_DEBUGGER == YES
  /* initialize debugger to disabled state,
    needs UP initialized so after INIT_RAM! */
  .word XT_DEBUGMINUS
.endif

.if WANT_TRANSPILER == YES
  /* initialize transpiler to disabled state */
  .word XT_TPILEMINUS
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

  /* Enable fault-to-THROW only once the VM initialization is complete. */
  .word XT_RVFAULTSREADY

.if HARTN > 1
.if WANT_HARTS_START == YES
  /* every hart above 0 runs Forth, in hart.serve, before turnkey */
  .word XT_HARTSDOTSTART
.endif
.endif

  .word XT_LBRACKET
  .word XT_TURNKEY    
  .word XT_QUIT       
  .word XT_EXIT
END WARM
