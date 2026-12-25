RAMALLOT "ms_timespec", 8

CODEWORD "1ms", N1MS /* ( -- ) sleep about 1 ms */
    push {r7}
    ldr  r0, =RAM_lower_ms_timespec
    movs r1, #0
    str  r1, [r0]                  @ tv_sec = 0
    ldr  r1, =1000000
    str  r1, [r0, #4]              @ tv_nsec = 1,000,000

    movs r1, #0                    @ rem = NULL
    movs r7, #162                @ nanosleep syscall
    swi #0
    pop {r7}
    NEXT
END N1MS

# : ms ( u-ms -- ) begin pause dup while 1ms 1- repeat drop ;
# pause-wait (common/ms-pause.md): pause first, then a ms a round; 0 ms
# is the one pause
COLON "ms", MS /* ( u-ms -- ) n ms, pause then wait; 0 ms pauses once */
MS_LOOP: /* begin */
    .word XT_PAUSE
    .word XT_DUP
    .word XT_DOCONDBRANCH, MS_DONE /* while */
    .word XT_N1MS
    .word XT_1MINUS
    .word XT_DOBRANCH, MS_LOOP /* repeat */
MS_DONE:
    .word XT_DROP
    .word XT_EXIT
END MS
