# transpiling lib/init-flash.frt on 2026/12/20 07:29:56

# SPDX-License-Identifier: GPL-3.0-only
# init-flash.frt: restore the values and defers compiled into flash after a
# reset. Source of init-flash in core/words/init-ram.s, called by warm right
# after the pvalue system has started (pv.init).
#
# Why: warm runs init-ram before pv.init. init-ram restores every value and
# defer with flag.init in forth-wordlist, but until pv.init has replayed the
# pvalues, forth-wordlist is still the image's head, so init-ram reaches only
# the core's words. A value or defer compiled into flash read 0 after every
# reset (snag 63 in the Pico 2 notes).
#
# init-flash walks forth-wordlist again after pv.init, newest first, so it
# meets the flash words before the core's, and stops at the image's head
# (core-wordlist): no core word is restored twice, and an empty flash
# dictionary costs nothing. Pvalues are skipped: pv.init has just replayed
# them. (inits) is headerless (no-wordlist): tpile+ sets nonly, so it is found
# while transpiling; for a plain load type nonly first.

# ================================================================================
# : (init-flash) ( ffa -- f )
# ================================================================================
COLON "(init-flash)", LPARENINITMINUSFLASHRPAREN /* ( ffa -- f ) */
/*
   restore the value or defer at ffa, if it is a flash word; false at the core
*/
    # dup core-wordlist = if drop false exit then   \ the image's head: stop
    .word XT_DUP, XT_CORE_WORDLIST, XT_EQUAL, XT_DOCONDBRANCH, 1f, XT_DROP, XT_FALSE, XT_FINISH
1:
    # dup @ flag.pvalue and if drop true exit then  \ a pvalue: pv.init's job
    .word XT_DUP, XT_FETCH, XT_FLAGDOTPVALUE, XT_AND, XT_DOCONDBRANCH, 2f, XT_DROP, XT_TRUE, XT_FINISH
2:
    # (inits)                                       \ as init-ram: restore if flag.init
    .word XT_DOINITS
    # ;
    .word XT_EXIT
END LPARENINITMINUSFLASHRPAREN

# ================================================================================
# : init-flash ( -- )
# ================================================================================
COLON "init-flash", INITMINUSFLASH /* ( -- ) */
/*
   values and defers compiled into flash, after pv.init
*/
    # ['] (init-flash) forth-wordlist traverse-wordlist
    .word XT_DOXLITERAL, XT_LPARENINITMINUSFLASHRPAREN, XT_FORTH_WORDLIST, XT_TRAVERSEWORDLIST
    # ;
    .word XT_EXIT
END INITMINUSFLASH
