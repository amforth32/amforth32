# No duplicate names found.
#======================================================================
#======================================================================
# transpiled from ms.f on 2026/04/29 10:36:29 (no ms.f in the tree);
# ms edited by hand on 2026/12/25 to pause-wait (common/ms-pause.md)
# : 1ms #10000 0 do 1 drop loop ;
# : ms ( u-ms -- ) begin pause dup while 1ms 1- repeat drop ;

# ----------------------------------------------------------------------
COLON "1ms", N1MS /* 1 ms busy loop */
	.word XT_DOLITERAL
	.word 10000
	.word XT_ZERO
	.word XT_DODO
N1MS_0002: /* do */
	.word XT_ONE
	.word XT_DROP
	.word XT_DOLOOP,N1MS_0002 /* loop */
N1MS_0001: /* (for ?do IF required) */
	.word XT_EXIT
END N1MS
# ----------------------------------------------------------------------
# pause-wait: pause first, then a ms a round; 0 ms is the one pause
COLON "ms", MS /* ( u-ms -- ) n ms, pause then wait; 0 ms pauses once */
MS_0001: /* begin */
	.word XT_PAUSE
	.word XT_DUP
	.word XT_DOCONDBRANCH,MS_0002 /* while */
	.word XT_N1MS
	.word XT_1MINUS
	.word XT_DOBRANCH,MS_0001 /* repeat */
MS_0002:
	.word XT_DROP
	.word XT_EXIT
END MS
# ----------------------------------------------------------------------
COLON "tick@" , TICKFETCH /* fetch free running counter value (not implemented) */
    .word XT_DOLITERAL
    .word EUNSUP
    .word XT_THROW
END TICKFETCH
