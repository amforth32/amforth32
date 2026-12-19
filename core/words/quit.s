# SPDX-License-Identifier: GPL-3.0-only
COLON "quit", QUIT /* ( -- ) top level frame of the VM, endless loop */
/* QUIT initializes stack pointers by reading them from the user area and enters the traditional ACCEPT-INTERPRET loop that never ends.
It provides the topmost exception catcher as well. Depending on the exception thrown, it prints an error message and restarts itself.
*/
    .word XT_LBRACKET

PFA_QUIT2:
    .word XT_STATE, XT_FETCH,XT_ZEROEQUAL
    .word XT_DOCONDBRANCH, PFA_QUIT4
    .word XT_PROMPTREADY
PFA_QUIT4:
    .word XT_REFILL
    .word XT_PROMPTINPUT
    .word XT_DOCONDBRANCH,PFA_QUIT3
    .word XT_DOLITERAL
    .word XT_INTERPRET
    .word XT_CATCH
    .word XT_QDUP
    .word XT_DOCONDBRANCH,PFA_QUIT3
.if WANT_THROWTXT == YES
    # Save the return stack and throw code to trace_stack.
    # It is important that no colon words run between CATCH and TRACE_SAVE.
    .word XT_DUP, XT_TRACE_SAVE
.endif
	.word XT_DUP
	.word XT_DOLITERAL, -2, XT_LESS
	.word XT_DOCONDBRANCH, PFA_QUIT5
	.word XT_PROMPTERROR
PFA_QUIT5:
	.word XT_DOBRANCH, PFA_QUIT
PFA_QUIT3:
    .word XT_PROMPTOK
    .word XT_DOBRANCH,PFA_QUIT2
END QUIT

