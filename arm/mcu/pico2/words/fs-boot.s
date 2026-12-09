# SPDX-License-Identifier: GPL-3.0-only

# Run boot.frt from the file system at power-up (called by the turnkey after
# the banner). A key within 2 s skips it; a NUL does not count (after a
# reset the UART can deliver one, RT1). Errors are printed as quit prints
# them (below -2: .error; abort" prints its own message) and the boot goes on
# to the prompt. No boot.frt: nothing, no wait.
#
# : fs.boot ( -- )
#   s" boot.frt" fs.file? 0= if exit then 2drop
#   cr ." boot.frt (any key skips)" cr
#   2000 0 ?do
#     key? if key if ." boot.frt skipped" cr unloop exit then then 1 ms
#   loop
#   s" boot.frt" ['] fs.included catch ?dup if
#     dup -2 < if .error else drop then 2drop cr ." boot.frt failed" cr
#   then ;

COLON "fs.boot", FSDOTBOOT /* ( -- ) run boot.frt from the file system; a key within 2 s skips it */
    STRING "boot.frt"
    .word XT_FSDOTFILEQ, XT_ZEROEQUAL, XT_DOCONDBRANCH, 1f, XT_EXIT
1:  .word XT_2DROP, XT_CR
    STRING "boot.frt (any key skips)"
    .word XT_TYPE, XT_CR
    .word XT_DOLITERAL, 2000, XT_ZERO, XT_QDOCHECK, XT_DOCONDBRANCH, 3f, XT_DODO
2:  .word XT_KEYQ, XT_DOCONDBRANCH, 4f
    .word XT_KEY, XT_DOCONDBRANCH, 4f
    STRING "boot.frt skipped"
    .word XT_TYPE, XT_CR, XT_UNLOOP, XT_EXIT
4:  .word XT_ONE, XT_MS, XT_DOLOOP, 2b
3:  STRING "boot.frt"
    .word XT_DOLITERAL, XT_FSDOTINCLUDED, XT_CATCH
    .word XT_QDUP, XT_DOCONDBRANCH, 5f
.if WANT_THROWTXT == YES
    # as in quit: no colon word between catch and task.save.trace
    .word XT_TASK_SAVE_TRACE
.endif
    .word XT_DUP, XT_DOLITERAL, -2, XT_LESS, XT_DOCONDBRANCH, 6f
    .word XT_PROMPTERROR, XT_DOBRANCH, 7f
6:  .word XT_DROP
7:  .word XT_2DROP, XT_CR
    STRING "boot.frt failed"
    .word XT_TYPE, XT_CR
5:  .word XT_EXIT
END FSDOTBOOT
