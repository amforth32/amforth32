# transpiling arm/src/ms.f on 2026/12/24 23:38:08

# ================================================================================
# : ms \# ( n -- ) delay n milliseconds, calling PAUSE; 0 ms pauses once
# ================================================================================
COLON "ms", MS /* ( n -- ) delay n milliseconds, calling PAUSE; 0 ms pauses once */
/*

   Using Systick for the default ARM implementation of ms as that is available
   on any Cortex-M target. May be overridden in specific targets.

   SYSTICK_TICKS_PER_MS is supplied by the MCU configuration and must match
   the clock selected by systick.init.
   0 ms pauses once: any n > 0 pauses in the loop below anyway, so ms is
   always a scheduling point (common/ms-pause.md)
*/
    # dup 0= if drop pause exit then
    .word XT_DUP, XT_ZEROEQUAL, XT_DOCONDBRANCH, 1f, XT_DROP, XT_PAUSE, XT_FINISH
1:
    # systick@
    .word XT_SYSTICK_FETCH
    # begin
2:      # \ ( n start )
        # over 0= if 2drop exit then
        .word XT_OVER, XT_ZEROEQUAL, XT_DOCONDBRANCH, 3f, XT_2DROP, XT_FINISH
3:
        # begin
            # \ ( n start )
            # pause
            .word XT_PAUSE
            # systick@
            .word XT_SYSTICK_FETCH
            # over over - \ ( n start end elapsed )
            .word XT_OVER, XT_OVER, XT_MINUS
            # \ if elapsed is negative due to systick rollover,
            # \ adjust it by adding timer's 24-bit period (2^24)
            # dup 0< if $01000000 + then
            .word XT_DUP, XT_ZEROLESS, XT_DOCONDBRANCH, 4f, XT_DOLITERAL, 0x1000000, XT_PLUS
4:
            # \ if elapsed is more than 1 ms leave the loop,
            # \ otherwise drop elapsed and end, and loop again
            # dup symbol SYSTICK_TICKS_PER_MS > dup not if
            .word XT_DUP, XT_DOLITERAL, SYSTICK_TICKS_PER_MS, XT_GREATER, XT_DUP, XT_NOT, XT_DOCONDBRANCH, 5f
                # nip nip
                .word XT_NIP, XT_NIP
            # then
5:      # until
        .word XT_DOCONDBRANCH, 3b
        # \ ( n start end elapsed )
        # \ adjust end with elapsed so that it reflects where 1ms elapsed
        # \ end = end + (elapsed - SYSTICK_TICKS_PER_MS)
        # symbol SYSTICK_TICKS_PER_MS - +
        .word XT_DOLITERAL, SYSTICK_TICKS_PER_MS, XT_MINUS, XT_PLUS
        # \ fix ajdusted end if it exceeds the timer range
        # $00ffffff and
        .word XT_DOLITERAL, 0xFFFFFF, XT_AND
        # \ end is now the new start and decrement n
        # nip swap 1- swap
        .word XT_NIP, XT_SWAP, XT_1MINUS, XT_SWAP
    # again
    .word XT_DOBRANCH, 2b
    # ;
    .word XT_EXIT
END MS
