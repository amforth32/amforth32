\ SPDX-License-Identifier: GPL-3.0-only
\ init-flash.frt: restore the values and defers compiled into flash after a
\ reset. Source of init-flash in core/words/init-ram.s, called by warm right
\ after the pvalue system has started (pv.init).
\
\ Why: warm runs init-ram before pv.init. init-ram restores every value and
\ defer with flag.init in forth-wordlist, but until pv.init has replayed the
\ pvalues, forth-wordlist is still the image's head, so init-ram reaches only
\ the core's words. A value or defer compiled into flash read 0 after every
\ reset (snag 63 in the Pico 2 notes).
\
\ init-flash walks forth-wordlist again after pv.init, newest first, so it
\ meets the flash words before the core's, and stops at the image's head
\ (core-wordlist): no core word is restored twice, and an empty flash
\ dictionary costs nothing. Pvalues are skipped: pv.init has just replayed
\ them. (inits) is headerless (no-wordlist): tpile+ sets nonly, so it is found
\ while transpiling; for a plain load type nonly first.

\ restore the value or defer at ffa, if it is a flash word; false at the core
: (init-flash) ( ffa -- f )
  dup core-wordlist = if drop false exit then   \ the image's head: stop
  dup @ flag.pvalue and if drop true exit then  \ a pvalue: pv.init's job
  (inits)                                       \ as init-ram: restore if flag.init
;

\ values and defers compiled into flash, after pv.init
: init-flash ( -- )
  ['] (init-flash) forth-wordlist traverse-wordlist
;
