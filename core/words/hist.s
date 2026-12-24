# transpiling core/src/hist.tpf on 2026/12/24 20:01:00

# SPDX-License-Identifier: GPL-3.0-only
# core/src/hist.tpf: line editing and history for the Forth prompt, in any
# VT100 terminal (screen, minicom, picocom). Needs nothing but the core.
# Transpiles to core/words/hist.s (make transpile; transpile-check proves it
# a pure transpile), in the image when WANT_HIST is YES. Also loads as a
# library; loaded again, -hist the copy before first.
# Nothing runs at load: the prompt reads lines as before until +hist.
#
# +hist              on
# -hist              off: the prompt reads lines as before
#
# Up Down, C-p C-n            earlier, later line
# Left Right, C-b C-f         move      C-a C-e, Home End   line start, end
# Backspace (C-h), DEL $7F    delete back        C-d Delete    delete here
# C-k  kill to the line end              C-u      kill the whole line
# C-y  put the last kill in at the cursor
# Return                      take the line, wherever the cursor is
#
# hist.on is the state, true or false. A program may store false there and
# later put the old value back: the next prompt follows it.
#
# refill reads the line (hist.refill). fs.included saves and restores
# refill, so a +hist in boot.frt would be undone at the end of the file:
# hist.ready, in .ready, puts hist.refill back at each prompt. hist.ok, in
# .ok, is for lines skipped by [if]: condcomp.s answers them with ok only
# when refill is refill-tib, so hist.refill does it here.
#
# Plain typing echoes as accept does, so amforth-shell works with it on.
# Other control characters are ignored (accept makes them blanks).
# A line wider than the terminal can be typed, but not edited across the
# wrap. The history is in RAM: a reset clears it.
# Loaded as a library, in RAM: -hist before empty.ram or boot>flash, or the
# prompt calls words that are gone.

# --- state ---

# ================================================================================
# #1024 constant hist.size          \ the history, bytes
# ================================================================================
CONSTANT "hist.size", HISTDOTSIZE, 0x400
END HISTDOTSIZE
# ================================================================================
# variable hist.on                  \ true: on
# ================================================================================
VARIABLE "hist.on", HISTDOTON
END HISTDOTON
# ================================================================================
# variable hist.old                 \ the .ready before +hist
# ================================================================================
VARIABLE "hist.old", HISTDOTOLD
END HISTDOTOLD
# ================================================================================
# variable hist.oldok               \ the .ok before +hist
# ================================================================================
VARIABLE "hist.oldok", HISTDOTOLDOK
END HISTDOTOLDOK
# ================================================================================
# variable hist.due                 \ a line was read and not answered yet
# ================================================================================
VARIABLE "hist.due", HISTDOTDUE
END HISTDOTDUE
# ================================================================================
# variable hist.a                   \ the line: address
# ================================================================================
VARIABLE "hist.a", HISTDOTA
END HISTDOTA
# ================================================================================
# variable hist.n                   \ its length
# ================================================================================
VARIABLE "hist.n", HISTDOTN
END HISTDOTN
# ================================================================================
# variable hist.c                   \ the cursor in it
# ================================================================================
VARIABLE "hist.c", HISTDOTC
END HISTDOTC
# ================================================================================
# hist.size buffer: hist.b          \ entries, oldest first: length, text, length
# ================================================================================
NVARIABLE "hist.b", HISTDOTB, 256
END HISTDOTB
# ================================================================================
# variable hist.e                   \ bytes used in it
# ================================================================================
VARIABLE "hist.e", HISTDOTE
END HISTDOTE
# ================================================================================
# variable hist.p                   \ the entry shown; hist.e: the new line
# ================================================================================
VARIABLE "hist.p", HISTDOTP
END HISTDOTP
# ================================================================================
# refill-buf-size buffer: hist.d    \ the new line while an entry is shown
# ================================================================================
NVARIABLE "hist.d", HISTDOTD, 24
END HISTDOTD
# ================================================================================
# variable hist.dn                  \ and its length
# ================================================================================
VARIABLE "hist.dn", HISTDOTDN
END HISTDOTDN
# ================================================================================
# refill-buf-size buffer: hist.kb   \ the last kill
# ================================================================================
NVARIABLE "hist.kb", HISTDOTKB, 24
END HISTDOTKB
# ================================================================================
# variable hist.kn                  \ and its length
# ================================================================================
VARIABLE "hist.kn", HISTDOTKN
END HISTDOTKN

# --- the line ---

# ================================================================================
# : hist.back ( n -- ) 0 ?do 8 emit loop ;
# ================================================================================
COLON "hist.back", HISTDOTBACK /* ( n -- ) */
.word XT_ZERO, XT_QDOCHECK, XT_DOCONDBRANCH, 1f, XT_DODO
2: .word XT_DOLITERAL, 0x8, XT_EMIT, XT_DOLOOP, 2b
1: .word XT_EXIT
END HISTDOTBACK
# ================================================================================
# : hist.tail ( -- c-addr u )       \ from the cursor to the end
# ================================================================================
COLON "hist.tail", HISTDOTTAIL /* ( -- c-addr u ) from the cursor to the end */
    # hist.a @ hist.c @ + hist.n @ hist.c @ - ;
    .word XT_HISTDOTA, XT_FETCH, XT_HISTDOTC, XT_FETCH, XT_PLUS, XT_HISTDOTN, XT_FETCH, XT_HISTDOTC, XT_FETCH, XT_MINUS, XT_EXIT
END HISTDOTTAIL
# ================================================================================
# : hist.show ( n -- )              \ the tail again, n blanks, cursor back
# ================================================================================
COLON "hist.show", HISTDOTSHOW /* ( n -- ) the tail again, n blanks, cursor back */
    # hist.tail type dup 0 ?do space loop hist.tail nip + hist.back ;
    .word XT_HISTDOTTAIL, XT_TYPE, XT_DUP, XT_ZERO, XT_QDOCHECK, XT_DOCONDBRANCH, 1f, XT_DODO
2:  .word XT_SPACE, XT_DOLOOP, 2b
1:  .word XT_HISTDOTTAIL, XT_NIP, XT_PLUS, XT_HISTDOTBACK, XT_EXIT
END HISTDOTSHOW
# ================================================================================
# : hist.left ( -- ) hist.c @ if 8 emit -1 hist.c +! then ;
# ================================================================================
COLON "hist.left", HISTDOTLEFT /* ( -- ) */
.word XT_HISTDOTC, XT_FETCH, XT_DOCONDBRANCH, 1f, XT_DOLITERAL, 0x8, XT_EMIT, XT_MINUSONE, XT_HISTDOTC, XT_PLUSSTORE
1: .word XT_EXIT
END HISTDOTLEFT
# ================================================================================
# : hist.right ( -- )
# ================================================================================
COLON "hist.right", HISTDOTRIGHT /* ( -- ) */
    # hist.tail if c@ emit 1 hist.c +! else drop then ;
    .word XT_HISTDOTTAIL, XT_DOCONDBRANCH, 1f, XT_CFETCH, XT_EMIT, XT_ONE, XT_HISTDOTC, XT_PLUSSTORE, XT_DOBRANCH, 2f
1:  .word XT_DROP
2:  .word XT_EXIT
END HISTDOTRIGHT
# ================================================================================
# : hist.home ( -- ) hist.c @ hist.back 0 hist.c ! ;
# ================================================================================
COLON "hist.home", HISTDOTHOME /* ( -- ) */
.word XT_HISTDOTC, XT_FETCH, XT_HISTDOTBACK, XT_ZERO, XT_HISTDOTC, XT_STORE, XT_EXIT
END HISTDOTHOME
# ================================================================================
# : hist.end ( -- ) hist.tail type hist.n @ hist.c ! ;
# ================================================================================
COLON "hist.end", HISTDOTEND /* ( -- ) */
.word XT_HISTDOTTAIL, XT_TYPE, XT_HISTDOTN, XT_FETCH, XT_HISTDOTC, XT_STORE, XT_EXIT
END HISTDOTEND
# ================================================================================
# : hist.ins ( c -- )               \ a full line drops it, as accept does
# ================================================================================
COLON "hist.ins", HISTDOTINS /* ( c -- ) a full line drops it, as accept does */
    # hist.n @ refill-buf-size < 0= if drop exit then
    .word XT_HISTDOTN, XT_FETCH, XT_REFILL_BUF_SIZE, XT_LESS, XT_ZEROEQUAL, XT_DOCONDBRANCH, 1f, XT_DROP, XT_FINISH
1:
    # hist.tail over 1+ swap move
    .word XT_HISTDOTTAIL, XT_OVER, XT_1PLUS, XT_SWAP, XT_MOVE
    # dup hist.a @ hist.c @ + c! 1 hist.n +! 1 hist.c +!
    .word XT_DUP, XT_HISTDOTA, XT_FETCH, XT_HISTDOTC, XT_FETCH, XT_PLUS, XT_CSTORE, XT_ONE, XT_HISTDOTN, XT_PLUSSTORE, XT_ONE, XT_HISTDOTC, XT_PLUSSTORE
    # emit 0 hist.show ;
    .word XT_EMIT, XT_ZERO, XT_HISTDOTSHOW, XT_EXIT
END HISTDOTINS
# ================================================================================
# : hist.del ( -- )                 \ the character at the cursor
# ================================================================================
COLON "hist.del", HISTDOTDEL /* ( -- ) the character at the cursor */
    # hist.tail dup 0= if 2drop exit then
    .word XT_HISTDOTTAIL, XT_DUP, XT_ZEROEQUAL, XT_DOCONDBRANCH, 1f, XT_2DROP, XT_FINISH
1:
    # 1- over 1+ -rot move -1 hist.n +! 1 hist.show ;
    .word XT_1MINUS, XT_OVER, XT_1PLUS, XT_MROT, XT_MOVE, XT_MINUSONE, XT_HISTDOTN, XT_PLUSSTORE, XT_ONE, XT_HISTDOTSHOW, XT_EXIT
END HISTDOTDEL
# ================================================================================
# : hist.bs ( -- ) hist.c @ if hist.left hist.del then ;
# ================================================================================
COLON "hist.bs", HISTDOTBS /* ( -- ) */
.word XT_HISTDOTC, XT_FETCH, XT_DOCONDBRANCH, 1f, XT_HISTDOTLEFT, XT_HISTDOTDEL
1: .word XT_EXIT
END HISTDOTBS
# ================================================================================
# : hist.cut ( -- )                 \ delete to the end
# ================================================================================
COLON "hist.cut", HISTDOTCUT /* ( -- ) delete to the end */
    # hist.tail nip dup 0 ?do space loop hist.back hist.c @ hist.n ! ;
    .word XT_HISTDOTTAIL, XT_NIP, XT_DUP, XT_ZERO, XT_QDOCHECK, XT_DOCONDBRANCH, 1f, XT_DODO
2:  .word XT_SPACE, XT_DOLOOP, 2b
1:  .word XT_HISTDOTBACK, XT_HISTDOTC, XT_FETCH, XT_HISTDOTN, XT_STORE, XT_EXIT
END HISTDOTCUT
# ================================================================================
# : hist.kill ( -- )                \ the same, kept for C-y
# ================================================================================
COLON "hist.kill", HISTDOTKILL /* ( -- ) the same, kept for C-y */
    # hist.tail dup if dup hist.kn ! hist.kb swap move else 2drop then hist.cut ;
    .word XT_HISTDOTTAIL, XT_DUP, XT_DOCONDBRANCH, 1f, XT_DUP, XT_HISTDOTKN, XT_STORE, XT_HISTDOTKB, XT_SWAP, XT_MOVE, XT_DOBRANCH, 2f
1:  .word XT_2DROP
2:  .word XT_HISTDOTCUT, XT_EXIT
END HISTDOTKILL
# ================================================================================
# : hist.killall ( -- ) hist.home hist.kill ;
# ================================================================================
COLON "hist.killall", HISTDOTKILLALL /* ( -- ) */
.word XT_HISTDOTHOME, XT_HISTDOTKILL, XT_EXIT
END HISTDOTKILLALL
# ================================================================================
# : hist.yank ( -- ) hist.kn @ 0 ?do hist.kb i + c@ hist.ins loop ;
# ================================================================================
COLON "hist.yank", HISTDOTYANK /* ( -- ) */
.word XT_HISTDOTKN, XT_FETCH, XT_ZERO, XT_QDOCHECK, XT_DOCONDBRANCH, 1f, XT_DODO
2: .word XT_HISTDOTKB, XT_I, XT_PLUS, XT_CFETCH, XT_HISTDOTINS, XT_DOLOOP, 2b
1: .word XT_EXIT
END HISTDOTYANK
# ================================================================================
# : hist.put ( c-addr u -- )        \ another line in its place
# ================================================================================
COLON "hist.put", HISTDOTPUT /* ( c-addr u -- ) another line in its place */
    # hist.home hist.cut dup hist.n ! hist.a @ swap move hist.end ;
    .word XT_HISTDOTHOME, XT_HISTDOTCUT, XT_DUP, XT_HISTDOTN, XT_STORE, XT_HISTDOTA, XT_FETCH, XT_SWAP, XT_MOVE, XT_HISTDOTEND, XT_EXIT
END HISTDOTPUT

# --- the history ---

# ================================================================================
# : hist.len ( n -- u ) hist.b + c@ ; \ the length byte at n
# ================================================================================
COLON "hist.len", HISTDOTLEN /* ( n -- u ) */
.word XT_HISTDOTB, XT_PLUS, XT_CFETCH, XT_EXIT
END HISTDOTLEN
# ================================================================================
# : hist.entry ( -- c-addr u ) hist.p @ dup hist.b + 1+ swap hist.len ;
# ================================================================================
COLON "hist.entry", HISTDOTENTRY /* ( -- c-addr u ) */
.word XT_HISTDOTP, XT_FETCH, XT_DUP, XT_HISTDOTB, XT_PLUS, XT_1PLUS, XT_SWAP, XT_HISTDOTLEN, XT_EXIT
END HISTDOTENTRY
# ================================================================================
# : hist.up ( -- )
# ================================================================================
COLON "hist.up", HISTDOTUP /* ( -- ) */
    # hist.p @ 0= if exit then
    .word XT_HISTDOTP, XT_FETCH, XT_ZEROEQUAL, XT_DOCONDBRANCH, 1f, XT_FINISH
1:
    # hist.p @ hist.e @ = if          \ leaving the new line: keep it
    .word XT_HISTDOTP, XT_FETCH, XT_HISTDOTE, XT_FETCH, XT_EQUAL, XT_DOCONDBRANCH, 2f
    # hist.a @ hist.d hist.n @ move hist.n @ hist.dn !
    .word XT_HISTDOTA, XT_FETCH, XT_HISTDOTD, XT_HISTDOTN, XT_FETCH, XT_MOVE, XT_HISTDOTN, XT_FETCH, XT_HISTDOTDN, XT_STORE
    # then
2:  # hist.p @ dup 1- hist.len - 2 - hist.p ! hist.entry hist.put ;
    .word XT_HISTDOTP, XT_FETCH, XT_DUP, XT_1MINUS, XT_HISTDOTLEN, XT_MINUS, XT_TWO, XT_MINUS, XT_HISTDOTP, XT_STORE, XT_HISTDOTENTRY, XT_HISTDOTPUT, XT_EXIT
END HISTDOTUP
# ================================================================================
# : hist.down ( -- )
# ================================================================================
COLON "hist.down", HISTDOTDOWN /* ( -- ) */
    # hist.p @ hist.e @ = if exit then
    .word XT_HISTDOTP, XT_FETCH, XT_HISTDOTE, XT_FETCH, XT_EQUAL, XT_DOCONDBRANCH, 1f, XT_FINISH
1:
    # hist.p @ dup hist.len + 2 + dup hist.p !
    .word XT_HISTDOTP, XT_FETCH, XT_DUP, XT_HISTDOTLEN, XT_PLUS, XT_TWO, XT_PLUS, XT_DUP, XT_HISTDOTP, XT_STORE
    # hist.e @ = if hist.d hist.dn @ else hist.entry then hist.put ;
    .word XT_HISTDOTE, XT_FETCH, XT_EQUAL, XT_DOCONDBRANCH, 2f, XT_HISTDOTD, XT_HISTDOTDN, XT_FETCH, XT_DOBRANCH, 3f
2:  .word XT_HISTDOTENTRY
3:  .word XT_HISTDOTPUT, XT_EXIT
END HISTDOTDOWN
# ================================================================================
# : hist.drop ( -- )                \ forget the oldest entry
# ================================================================================
COLON "hist.drop", HISTDOTDROP /* ( -- ) forget the oldest entry */
    # 0 hist.len 2 + dup hist.b + hist.b rot hist.e @ swap - dup hist.e ! move ;
    .word XT_ZERO, XT_HISTDOTLEN, XT_TWO, XT_PLUS, XT_DUP, XT_HISTDOTB, XT_PLUS, XT_HISTDOTB, XT_ROT, XT_HISTDOTE, XT_FETCH, XT_SWAP, XT_MINUS, XT_DUP, XT_HISTDOTE, XT_STORE, XT_MOVE, XT_EXIT
END HISTDOTDROP
# ================================================================================
# : hist.same? ( -- f )             \ the line is the newest entry
# ================================================================================
COLON "hist.same?", HISTDOTSAMEQ /* ( -- f ) the line is the newest entry */
    # hist.e @ dup 0= if exit then
    .word XT_HISTDOTE, XT_FETCH, XT_DUP, XT_ZEROEQUAL, XT_DOCONDBRANCH, 1f, XT_FINISH
1:
    # dup 1- hist.len - 2 - hist.p ! hist.entry hist.a @ hist.n @ compare 0= ;
    .word XT_DUP, XT_1MINUS, XT_HISTDOTLEN, XT_MINUS, XT_TWO, XT_MINUS, XT_HISTDOTP, XT_STORE, XT_HISTDOTENTRY, XT_HISTDOTA, XT_FETCH, XT_HISTDOTN, XT_FETCH, XT_COMPARE, XT_ZEROEQUAL, XT_EXIT
END HISTDOTSAMEQ
# ================================================================================
# : hist.add ( -- )                 \ not an empty line, nor the same again
# ================================================================================
COLON "hist.add", HISTDOTADD /* ( -- ) not an empty line, nor the same again */
    # hist.n @ 0= if exit then hist.same? if exit then
    .word XT_HISTDOTN, XT_FETCH, XT_ZEROEQUAL, XT_DOCONDBRANCH, 1f, XT_FINISH
1:  .word XT_HISTDOTSAMEQ, XT_DOCONDBRANCH, 2f, XT_FINISH
2:
    # begin hist.e @ hist.n @ + 2 + hist.size > while hist.drop repeat
    .word XT_HISTDOTE, XT_FETCH, XT_HISTDOTN, XT_FETCH, XT_PLUS, XT_TWO, XT_PLUS, XT_HISTDOTSIZE, XT_GREATER, XT_DOCONDBRANCH, 3f, XT_HISTDOTDROP, XT_DOBRANCH, 2b
3:
    # hist.n @ hist.b hist.e @ + 2dup c!
    .word XT_HISTDOTN, XT_FETCH, XT_HISTDOTB, XT_HISTDOTE, XT_FETCH, XT_PLUS, XT_2DUP, XT_CSTORE
    # 1+ hist.a @ over hist.n @ move over + c!
    .word XT_1PLUS, XT_HISTDOTA, XT_FETCH, XT_OVER, XT_HISTDOTN, XT_FETCH, XT_MOVE, XT_OVER, XT_PLUS, XT_CSTORE
    # hist.n @ 2 + hist.e +! ;
    .word XT_HISTDOTN, XT_FETCH, XT_TWO, XT_PLUS, XT_HISTDOTE, XT_PLUSSTORE, XT_EXIT
END HISTDOTADD

# --- keys ---
# A key is one number: the character, $200 + x for ESC [ x and ESC O x, or
# $300 + n for ESC [ n ~. Any other key after an ESC counts as itself.

# ================================================================================
# : hist.param ( c -- n c' )        \ the number of ESC [ n ; m x, and x
# ================================================================================
COLON "hist.param", HISTDOTPARAM /* ( c -- n c' ) the number of ESC [ n ; m x, and x */
    # 0 swap begin dup [char] 0 - dup #10 u< while
    .word XT_ZERO, XT_SWAP
1:  .word XT_DUP, XT_DOLITERAL, 0x30, XT_MINUS, XT_DUP, XT_DOLITERAL, 0xA, XT_ULESS, XT_DOCONDBRANCH, 2f
    # nip swap #10 * + key
    .word XT_NIP, XT_SWAP, XT_DOLITERAL, 0xA, XT_STAR, XT_PLUS, XT_KEY
    # repeat drop
    .word XT_DOBRANCH, 1b
2:  .word XT_DROP
    # begin dup $30 $40 within while drop key repeat ;
3:  .word XT_DUP, XT_DOLITERAL, 0x30, XT_DOLITERAL, 0x40, XT_WITHIN, XT_DOCONDBRANCH, 4f, XT_DROP, XT_KEY, XT_DOBRANCH, 3b
4:  .word XT_EXIT
END HISTDOTPARAM
# ================================================================================
# : hist.key ( -- k )
# ================================================================================
COLON "hist.key", HISTDOTKEY /* ( -- k ) */
    # key begin dup #27 = while
    .word XT_KEY
1:  .word XT_DUP, XT_DOLITERAL, 0x1B, XT_EQUAL, XT_DOCONDBRANCH, 2f
    # drop key dup [char] [ = over [char] O = or if
    .word XT_DROP, XT_KEY, XT_DUP, XT_DOLITERAL, 0x5B, XT_EQUAL, XT_OVER, XT_DOLITERAL, 0x4F, XT_EQUAL, XT_OR, XT_DOCONDBRANCH, 3f
      # drop key hist.param
      .word XT_DROP, XT_KEY, XT_HISTDOTPARAM
      # dup [char] ~ = if drop $300 + else nip $200 + then exit
      .word XT_DUP, XT_DOLITERAL, 0x7E, XT_EQUAL, XT_DOCONDBRANCH, 4f, XT_DROP, XT_DOLITERAL, 0x300, XT_PLUS, XT_DOBRANCH, 5f
4:    .word XT_NIP, XT_DOLITERAL, 0x200, XT_PLUS
5:    .word XT_FINISH
    # then
3:  # repeat ;
    .word XT_DOBRANCH, 1b
2:  .word XT_EXIT
END HISTDOTKEY

# ================================================================================
# : hist.find ( k -- xt | 0 )
# ================================================================================
COLON "hist.find", HISTDOTFIND /* ( k -- xt | 0 ) */
/*
   a case, not a table of key, xt pairs: the transpiler writes an xt stored
   in a create table as the RAM address it had while transpiling (snag 91)
*/
    # case
    # $01 of ['] hist.home endof
    .word XT_DOLITERAL, 0x1, XT_OVER, XT_EQUAL, XT_DOCONDBRANCH, 1f, XT_DROP, XT_DOXLITERAL, XT_HISTDOTHOME, XT_DOBRANCH, 2f
1:
    # $02 of ['] hist.left endof
    .word XT_DOLITERAL, 0x2, XT_OVER, XT_EQUAL, XT_DOCONDBRANCH, 3f, XT_DROP, XT_DOXLITERAL, XT_HISTDOTLEFT, XT_DOBRANCH, 2f
3:
    # $04 of ['] hist.del endof
    .word XT_DOLITERAL, 0x4, XT_OVER, XT_EQUAL, XT_DOCONDBRANCH, 4f, XT_DROP, XT_DOXLITERAL, XT_HISTDOTDEL, XT_DOBRANCH, 2f
4:
    # $05 of ['] hist.end endof
    .word XT_DOLITERAL, 0x5, XT_OVER, XT_EQUAL, XT_DOCONDBRANCH, 5f, XT_DROP, XT_DOXLITERAL, XT_HISTDOTEND, XT_DOBRANCH, 2f
5:
    # $06 of ['] hist.right endof
    .word XT_DOLITERAL, 0x6, XT_OVER, XT_EQUAL, XT_DOCONDBRANCH, 6f, XT_DROP, XT_DOXLITERAL, XT_HISTDOTRIGHT, XT_DOBRANCH, 2f
6:
    # $08 of ['] hist.bs endof
    .word XT_DOLITERAL, 0x8, XT_OVER, XT_EQUAL, XT_DOCONDBRANCH, 7f, XT_DROP, XT_DOXLITERAL, XT_HISTDOTBS, XT_DOBRANCH, 2f
7:
    # $0B of ['] hist.kill endof
    .word XT_DOLITERAL, 0xB, XT_OVER, XT_EQUAL, XT_DOCONDBRANCH, 8f, XT_DROP, XT_DOXLITERAL, XT_HISTDOTKILL, XT_DOBRANCH, 2f
8:
    # $0E of ['] hist.down endof
    .word XT_DOLITERAL, 0xE, XT_OVER, XT_EQUAL, XT_DOCONDBRANCH, 9f, XT_DROP, XT_DOXLITERAL, XT_HISTDOTDOWN, XT_DOBRANCH, 2f
9:
    # $10 of ['] hist.up endof
    .word XT_DOLITERAL, 0x10, XT_OVER, XT_EQUAL, XT_DOCONDBRANCH, 10f, XT_DROP, XT_DOXLITERAL, XT_HISTDOTUP, XT_DOBRANCH, 2f
10:
    # $15 of ['] hist.killall endof
    .word XT_DOLITERAL, 0x15, XT_OVER, XT_EQUAL, XT_DOCONDBRANCH, 11f, XT_DROP, XT_DOXLITERAL, XT_HISTDOTKILLALL, XT_DOBRANCH, 2f
11:
    # $19 of ['] hist.yank endof
    .word XT_DOLITERAL, 0x19, XT_OVER, XT_EQUAL, XT_DOCONDBRANCH, 12f, XT_DROP, XT_DOXLITERAL, XT_HISTDOTYANK, XT_DOBRANCH, 2f
12:
    # $7F of ['] hist.bs endof
    .word XT_DOLITERAL, 0x7F, XT_OVER, XT_EQUAL, XT_DOCONDBRANCH, 13f, XT_DROP, XT_DOXLITERAL, XT_HISTDOTBS, XT_DOBRANCH, 2f
13:
    # $241 of ['] hist.up endof     \ ESC [ A
    .word XT_DOLITERAL, 0x241, XT_OVER, XT_EQUAL, XT_DOCONDBRANCH, 14f, XT_DROP, XT_DOXLITERAL, XT_HISTDOTUP, XT_DOBRANCH, 2f
14:
    # $242 of ['] hist.down endof
    .word XT_DOLITERAL, 0x242, XT_OVER, XT_EQUAL, XT_DOCONDBRANCH, 15f, XT_DROP, XT_DOXLITERAL, XT_HISTDOTDOWN, XT_DOBRANCH, 2f
15:
    # $243 of ['] hist.right endof
    .word XT_DOLITERAL, 0x243, XT_OVER, XT_EQUAL, XT_DOCONDBRANCH, 16f, XT_DROP, XT_DOXLITERAL, XT_HISTDOTRIGHT, XT_DOBRANCH, 2f
16:
    # $244 of ['] hist.left endof
    .word XT_DOLITERAL, 0x244, XT_OVER, XT_EQUAL, XT_DOCONDBRANCH, 17f, XT_DROP, XT_DOXLITERAL, XT_HISTDOTLEFT, XT_DOBRANCH, 2f
17:
    # $246 of ['] hist.end endof    \ End: ESC [ F
    .word XT_DOLITERAL, 0x246, XT_OVER, XT_EQUAL, XT_DOCONDBRANCH, 18f, XT_DROP, XT_DOXLITERAL, XT_HISTDOTEND, XT_DOBRANCH, 2f
18:
    # $248 of ['] hist.home endof   \ Home: ESC [ H
    .word XT_DOLITERAL, 0x248, XT_OVER, XT_EQUAL, XT_DOCONDBRANCH, 19f, XT_DROP, XT_DOXLITERAL, XT_HISTDOTHOME, XT_DOBRANCH, 2f
19:
    # $301 of ['] hist.home endof   \ Home: ESC [ 1 ~
    .word XT_DOLITERAL, 0x301, XT_OVER, XT_EQUAL, XT_DOCONDBRANCH, 20f, XT_DROP, XT_DOXLITERAL, XT_HISTDOTHOME, XT_DOBRANCH, 2f
20:
    # $303 of ['] hist.del endof    \ Delete
    .word XT_DOLITERAL, 0x303, XT_OVER, XT_EQUAL, XT_DOCONDBRANCH, 21f, XT_DROP, XT_DOXLITERAL, XT_HISTDOTDEL, XT_DOBRANCH, 2f
21:
    # $304 of ['] hist.end endof    \ End: ESC [ 4 ~
    .word XT_DOLITERAL, 0x304, XT_OVER, XT_EQUAL, XT_DOCONDBRANCH, 22f, XT_DROP, XT_DOXLITERAL, XT_HISTDOTEND, XT_DOBRANCH, 2f
22:
    # 0 swap
    .word XT_ZERO, XT_SWAP
    # endcase ;
    .word XT_DROP
2:  .word XT_EXIT
END HISTDOTFIND
# ================================================================================
# : hist.do ( k -- )
# ================================================================================
COLON "hist.do", HISTDOTDO /* ( k -- ) */
    # dup hist.find ?dup if nip execute exit then
    .word XT_DUP, XT_HISTDOTFIND, XT_QDUP, XT_DOCONDBRANCH, 1f, XT_NIP, XT_EXECUTE, XT_FINISH
1:
    # dup #9 = if drop bl then        \ a tab is a blank, as in accept
    .word XT_DUP, XT_DOLITERAL, 0x9, XT_EQUAL, XT_DOCONDBRANCH, 2f, XT_DROP, XT_BL
2:
    # dup bl $100 within if hist.ins else drop then ;
    .word XT_DUP, XT_BL, XT_DOLITERAL, 0x100, XT_WITHIN, XT_DOCONDBRANCH, 3f, XT_HISTDOTINS, XT_DOBRANCH, 4f
3:  .word XT_DROP
4:  .word XT_EXIT
END HISTDOTDO
# ================================================================================
# : hist.line ( -- )                \ read one line, to CR or LF
# ================================================================================
COLON "hist.line", HISTDOTLINE /* ( -- ) read one line, to CR or LF */
    # begin hist.key dup ?crlf 0= while hist.do repeat hist.end emit ;
1:  .word XT_HISTDOTKEY, XT_DUP, XT_CRLFQ, XT_ZEROEQUAL, XT_DOCONDBRANCH, 2f, XT_HISTDOTDO, XT_DOBRANCH, 1b
2:  .word XT_HISTDOTEND, XT_EMIT, XT_EXIT
END HISTDOTLINE

# --- on and off ---

# ================================================================================
# : hist.refill ( -- f )            \ refill while on
# ================================================================================
COLON "hist.refill", HISTDOTREFILL /* ( -- f ) refill while on */
    # hist.on @ 0= if ['] refill-tib is refill refill-tib exit then
    .word XT_HISTDOTON, XT_FETCH, XT_ZEROEQUAL, XT_DOCONDBRANCH, 1f, XT_DOXLITERAL, XT_REFILLTIB, XT_DOXLITERAL, XT_REFILL, XT_DEFER_STORE, XT_REFILLTIB, XT_FINISH
1:
    # hist.due @ if .ok then          \ the line before was skipped by [if]
    .word XT_HISTDOTDUE, XT_FETCH, XT_DOCONDBRANCH, 2f, XT_PROMPTOK
2:
    # tib hist.a ! 0 hist.n ! 0 hist.c ! hist.e @ hist.p !
    .word XT_TIB, XT_HISTDOTA, XT_STORE, XT_ZERO, XT_HISTDOTN, XT_STORE, XT_ZERO, XT_HISTDOTC, XT_STORE, XT_HISTDOTE, XT_FETCH, XT_HISTDOTP, XT_STORE
    # hist.line hist.add
    .word XT_HISTDOTLINE, XT_HISTDOTADD
    # hist.n @ #tib ! 0 >in ! true hist.due ! true ;
    .word XT_HISTDOTN, XT_FETCH, XT_NUMBERTIB, XT_STORE, XT_ZERO, XT_TO_IN, XT_STORE, XT_TRUE, XT_HISTDOTDUE, XT_STORE, XT_TRUE, XT_EXIT
END HISTDOTREFILL
# ================================================================================
# : hist.ok ( -- ) false hist.due ! hist.oldok @ execute ;
# ================================================================================
COLON "hist.ok", HISTDOTOK /* ( -- ) */
.word XT_FALSE, XT_HISTDOTDUE, XT_STORE, XT_HISTDOTOLDOK, XT_FETCH, XT_EXECUTE, XT_EXIT
END HISTDOTOK
# ================================================================================
# : hist.ready ( -- )               \ the prompt, then hist.refill if it is on
# ================================================================================
COLON "hist.ready", HISTDOTREADY /* ( -- ) the prompt, then hist.refill if it is on */
    # hist.old @ execute false hist.due !
    .word XT_HISTDOTOLD, XT_FETCH, XT_EXECUTE, XT_FALSE, XT_HISTDOTDUE, XT_STORE
    # hist.on @ if
    .word XT_HISTDOTON, XT_FETCH, XT_DOCONDBRANCH, 1f
    # ['] refill defer@ ['] refill-tib = if ['] hist.refill is refill then
    .word XT_DOXLITERAL, XT_REFILL, XT_DEFER_FETCH, XT_DOXLITERAL, XT_REFILLTIB, XT_EQUAL, XT_DOCONDBRANCH, 1f, XT_DOXLITERAL, XT_HISTDOTREFILL, XT_DOXLITERAL, XT_REFILL, XT_DEFER_STORE
1:
    # then ;
    .word XT_EXIT
END HISTDOTREADY
# ================================================================================
# : +hist ( -- )                    \ line editing and history on
# ================================================================================
COLON "+hist", PLUSHIST /* ( -- ) line editing and history on */
    # ['] .ready defer@ ['] hist.ready <> if
    .word XT_DOXLITERAL, XT_PROMPTREADY, XT_DEFER_FETCH, XT_DOXLITERAL, XT_HISTDOTREADY, XT_NOTEQUAL, XT_DOCONDBRANCH, 1f
    # ['] .ready defer@ hist.old ! ['] .ok defer@ hist.oldok !
    .word XT_DOXLITERAL, XT_PROMPTREADY, XT_DEFER_FETCH, XT_HISTDOTOLD, XT_STORE, XT_DOXLITERAL, XT_PROMPTOK, XT_DEFER_FETCH, XT_HISTDOTOLDOK, XT_STORE
    # ['] hist.ready is .ready ['] hist.ok is .ok
    .word XT_DOXLITERAL, XT_HISTDOTREADY, XT_DOXLITERAL, XT_PROMPTREADY, XT_DEFER_STORE, XT_DOXLITERAL, XT_HISTDOTOK, XT_DOXLITERAL, XT_PROMPTOK, XT_DEFER_STORE
    # then false hist.due ! true hist.on ! ;
1:  .word XT_FALSE, XT_HISTDOTDUE, XT_STORE, XT_TRUE, XT_HISTDOTON, XT_STORE, XT_EXIT
END PLUSHIST
# ================================================================================
# : -hist ( -- )                    \ off, every hook taken out
# ================================================================================
COLON "-hist", MINUSHIST /* ( -- ) off, every hook taken out */
    # false hist.on !
    .word XT_FALSE, XT_HISTDOTON, XT_STORE
    # ['] refill defer@ ['] hist.refill = if ['] refill-tib is refill then
    .word XT_DOXLITERAL, XT_REFILL, XT_DEFER_FETCH, XT_DOXLITERAL, XT_HISTDOTREFILL, XT_EQUAL, XT_DOCONDBRANCH, 1f, XT_DOXLITERAL, XT_REFILLTIB, XT_DOXLITERAL, XT_REFILL, XT_DEFER_STORE
1:
    # ['] .ready defer@ ['] hist.ready = if hist.old @ is .ready then
    .word XT_DOXLITERAL, XT_PROMPTREADY, XT_DEFER_FETCH, XT_DOXLITERAL, XT_HISTDOTREADY, XT_EQUAL, XT_DOCONDBRANCH, 2f, XT_HISTDOTOLD, XT_FETCH, XT_DOXLITERAL, XT_PROMPTREADY, XT_DEFER_STORE
2:
    # ['] .ok defer@ ['] hist.ok = if hist.oldok @ is .ok then ;
    .word XT_DOXLITERAL, XT_PROMPTOK, XT_DEFER_FETCH, XT_DOXLITERAL, XT_HISTDOTOK, XT_EQUAL, XT_DOCONDBRANCH, 3f, XT_HISTDOTOLDOK, XT_FETCH, XT_DOXLITERAL, XT_PROMPTOK, XT_DEFER_STORE
3:  .word XT_EXIT
END MINUSHIST
