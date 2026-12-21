# transpiling core/src/value.f on 2026/12/20 19:46:49

# SPDX-License-Identifier: GPL-3.0-only

# ================================================================================
# :~ value.compile ( x "name" -- ) \ compile value body shared by value and value~
# ================================================================================
NOCOLON "value.compile", VALUEDOTCOMPILE /* ( x "name" -- ) compile value body shared by value and value~ */
    # (create) reveal
    .word XT_DOCREATE, XT_REVEAL
    # ['] (value) @ compile,
    .word XT_DOXLITERAL, XT_DOVALUE, XT_FETCH, XT_COMPILECOMMA
.if WANT_TRANSPILER == YES
    # tpile.lit
    .word XT_TPILEDOTLIT
.endif
    # memmode if
    .word XT_MEMMODE, XT_DOCONDBRANCH, 1f
        # dup ram,            \ flash mode : ram pool a and [a]=x
        .word XT_DUP, XT_RAMCOMMA
    # else
    .word XT_DOBRANCH, 2f
1:
        # dp 4 cells + ,      \ ram mode   : ram dictionary a
        .word XT_DP, XT_FOUR, XT_CELLS, XT_PLUS, XT_COMMA
    # then
2:  # dup ,                   \  +4 default
    .word XT_DUP, XT_COMMA
    # ['] @ ,                 \  +8 getter
    .word XT_DOXLITERAL, XT_FETCH, XT_COMMA
    # ['] ! ,                 \ +12 setter
    .word XT_DOXLITERAL, XT_STORE, XT_COMMA
    # memmode if
    .word XT_MEMMODE, XT_DOCONDBRANCH, 3f
        # drop
        .word XT_DROP
    # else
    .word XT_DOBRANCH, 4f
3:
        # ,
        .word XT_COMMA
    # then                    \ ram mode : [a]=x
4:  # symbol XT_LBRACKET execute flash.flush
    .word XT_LBRACKET, XT_FLASHDOTFLUSH
.if WANT_TRANSPILER == YES
    # tpile.end
    .word XT_TPILEDOTEND
.endif
    # ;
    .word XT_EXIT
END VALUEDOTCOMPILE

# ================================================================================
# : value ( x "name" -- ) \ create value "name" with initial of x
# ================================================================================
COLON "value", VALUE /* ( x "name" -- ) create value "name" with initial of x */
    # flag.value flag.init or to flag.header
    .word XT_FLAGDOTVALUE, XT_FLAGDOTINIT, XT_OR, XT_DOTO, XT_FLAGDOTHEADER
.if WANT_TRANSPILER == YES
    # tpile.word
    .word XT_TPILEDOTWORD
.endif
    # value.compile ;
    .word XT_VALUEDOTCOMPILE, XT_EXIT
END VALUE

# ================================================================================
# : value~ ( x "name" -- ) \ create a value that will transpile as NOVAL
# ================================================================================
COLON "value~", VALUETILDE /* ( x "name" -- ) create a value that will transpile as NOVAL */
/*
   Equivalent to value; the only difference is that it will transpile as NOVAL.
*/
    # flag.value flag.init or to flag.header
    .word XT_FLAGDOTVALUE, XT_FLAGDOTINIT, XT_OR, XT_DOTO, XT_FLAGDOTHEADER
.if WANT_TRANSPILER == YES
    # tpile.noname
    .word XT_TPILEDOTNONAME
.endif
    # value.compile ;
    .word XT_VALUEDOTCOMPILE, XT_EXIT
END VALUETILDE
