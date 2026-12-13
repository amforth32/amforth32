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

# Compile boot.frt into the flash dictionary, on a running board (typed at
# the console; boot.frt itself loads into RAM). Every task but the operator
# (0) and the USB console (1) is put to sleep, the RAM copies and any older
# flash copy are forgotten, then boot.frt runs under >flash: its demo starts
# the tasks again, from the flash words. Later boots find the words compiled
# and only run demo. Again after a new cyw.frt or demo.frt (#fsappend);
# undo: empty.flash, then reset. An error: reported as fs.boot does, tasks
# asleep again (demo may have started them from the flash about to be
# erased), flash emptied (the next boot loads into RAM): reset the board.
#
# : boot.sleep ( -- )  taskn 2 ?do i -task loop ;   \ headerless
#
# : boot>flash ( -- )
#   boot.sleep
#   empty.ram empty.flash
#   >flash s" boot.frt" ['] fs.included catch ?dup if
#     boot.sleep
#     dup -2 < if .error else drop then 2drop
#     cr >ram empty.flash
#     ." boot>flash failed, reset the board" cr exit
#   then >ram ." boot.frt compiled into flash" cr ;

NOCOLON "boot.sleep", BOOTDOTSLEEP /* ( -- ) sleep every task but the operator (0) and the USB console (1) */
    .word XT_TASKN, XT_TWO, XT_QDOCHECK, XT_DOCONDBRANCH, 2f, XT_DODO
1:  .word XT_I, XT_MINUSTASK, XT_DOLOOP, 1b
2:  .word XT_EXIT
END BOOTDOTSLEEP

COLON "boot>flash", BOOT_TO_FLASH /* ( -- ) compile boot.frt into the flash dictionary; tasks 2.. sleep first */
    .word XT_BOOTDOTSLEEP
    .word XT_EMPTYDOTRAM, XT_EMPTYDOTFLASH
    .word XT_TO_FLASH
    STRING "boot.frt"
    .word XT_DOLITERAL, XT_FSDOTINCLUDED, XT_CATCH
    .word XT_QDUP, XT_DOCONDBRANCH, 5f
.if WANT_THROWTXT == YES
    # as in quit: no colon word between catch and task.save.trace
    .word XT_TASK_SAVE_TRACE
.endif
    .word XT_BOOTDOTSLEEP
    .word XT_DUP, XT_DOLITERAL, -2, XT_LESS, XT_DOCONDBRANCH, 3f
    .word XT_PROMPTERROR, XT_DOBRANCH, 4f
3:  .word XT_DROP
4:  .word XT_2DROP, XT_CR, XT_TO_RAM, XT_EMPTYDOTFLASH
    STRING "boot>flash failed, reset the board"
    .word XT_TYPE, XT_CR, XT_EXIT
5:  .word XT_TO_RAM
    STRING "boot.frt compiled into flash"
    .word XT_TYPE, XT_CR
    .word XT_EXIT
END BOOT_TO_FLASH

# Undo boot>flash: sleep every task but the operator and the USB console
# (they may run from the flash dictionary, which a bare empty.flash would
# erase under them), forget the RAM and flash words; after a reset boot.frt
# loads into RAM again. Works after either kind of boot.
#
# : boot>ram ( -- )
#   boot.sleep empty.ram empty.flash
#   ." flash dictionary empty, reset the board" cr ;

COLON "boot>ram", BOOT_TO_RAM /* ( -- ) undo boot>flash: tasks 2.. sleep, RAM and flash words forgotten; then reset */
    .word XT_BOOTDOTSLEEP, XT_EMPTYDOTRAM, XT_EMPTYDOTFLASH
    STRING "flash dictionary empty, reset the board"
    .word XT_TYPE, XT_CR
    .word XT_EXIT
END BOOT_TO_RAM
