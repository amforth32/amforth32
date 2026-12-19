/*
    Emits a stream of tokens when words are compiled. Tokens can be easily converted to ITC given a list of XT addresses (from a symbol table). See (#transpile directive in amforth-shell)

    Doesn't handle (see XT_COMMA references):
    * :noname (no word token or word XT emitted), use :~ instead
    * does> parent/child word
    * postpone
    * defer : no default action in Forth, so DEFER "name", LABEL, 0; use xdefer
      ( xt "name" -- ) for a default: an earlier word, or symbol XT_FOO before it
    * to : current definition compiles oddly, e.g.
        # pvp cell+ cell+ to pvp \ increment pvp
        .word XT_PVP, XT_CELLPLUS, XT_CELLPLUS, XT_DOXLITERAL, 0x400055A8, XT_DEFER_STORE
 */

VARIABLE "tpile", TPILE /* ( -- f ) transpiling status */
END TPILE

NOVAL "tpile.saved.order", TPILE_SAVED_ORDER, XT_ORDERDOTONLY /* tpile+ saved cfg-order XT to be restored by tpile- */
END TPILE_SAVED_ORDER

VARIABLE "tpile.data?", TPILE_DATAQ /* ( -- f ) currently compiling DATA */
END TPILE_DATAQ

COLON "tpile+", TPILEPLUS /* ( -- ) enable transpiling during compilation */
/* Also switches to RAM compilation (>ram) since the compiled result may not be valid.
   For example the transpiler cannot resolve symbols, it can just pass them through. */
    .word XT_FALSE, XT_TPILE_DATAQ, XT_STORE
    # switch to RAM dictionary
    .word XT_TO_RAM
    # save cfg-order and set it to nonly
    .word XT_DOLITERAL, XT_CFG_ORDER, XT_DEFER_FETCH, XT_DOTO, XT_TPILE_SAVED_ORDER, XT_NONLY
    .word XT_TRUE, XT_TPILE, XT_STORE, XT_EXIT
END TPILEPLUS

COLON "tpile-", TPILEMINUS /* ( -- ) disable transpiling during compilation */
    # restore saved cfg-order
    .word XT_TPILE_SAVED_ORDER, XT_DOLITERAL, XT_CFG_ORDER, XT_DEFER_STORE
    .word XT_FALSE, XT_TPILE, XT_STORE, XT_EXIT
END TPILEMINUS

NOVAL "tpile.tos.symbol?", TPILE_TOS_SYMBOLQ, 0 /* indicates that a symbol was pushed stack */
END TPILE_TOS_SYMBOLQ

IMMED "symbol", SYMBOL /* ( "name" -- s )(C: "name" -- ) emits assembler symbol token into transpiler output, compiles as a throw */
/* Only useful for source code that is to be transpiled since amforth does not have access to assembler symbols.
  To protect user from using the (invalid) compilation result that the transpiler produces, it is compiled as a throw.
  In interpreter mode pushed the name to data stack as a string, so that it can be potentially picked up by definition
  words like constant, value or comma (,) when transpiling. When not transpiling it is basically parse-name.
*/
    .word XT_PARSENAME
    .word XT_STATE, XT_FETCH, XT_DOCONDBRANCH, 4f
        # in compiler mode
        .word XT_COMPILE, XT_DOLITERAL
        .word XT_TPILE, XT_FETCH, XT_DOCONDBRANCH, 1f
            .word XT_DOLITERAL, 94, XT_EMIT /* ^ */
            .word XT_TPILE_SYM
1:      .word XT_2DROP
        # Compile as ETPSYM throw to prevent this version of the word being compiled from running,
        # instead the transpiled version of the word must be used.
        # Need to make sure transpiling is off while compiling the throw to not spoil transpiler output.
        # We already compiled XT_DOLITERAL above so we just need to append the ETPSYM literal to it.
        .word XT_TPILE, XT_FETCH, XT_FALSE, XT_TPILE, XT_STORE
        .word XT_DOLITERAL, ETPSYM, XT_COMMA, XT_COMPILE, XT_THROW
        .word XT_TPILE, XT_STORE
        .word XT_DOBRANCH, 3f
4:  /* else */
        # in interpreter mode mark the TOS as symbol and leave it there
        .word XT_TRUE, XT_DOTO, XT_TPILE_TOS_SYMBOLQ
3:  .word XT_EXIT
END SYMBOL

NOCOLON "tpile.kind", TPILE_KIND /* ( -- f ) word-type flags with flag.init masked off */
    .word XT_FLAGDOTHEADER, XT_FLAGDOTINIT, XT_INVERT, XT_AND, XT_EXIT
END TPILE_KIND

NOCOLON "tpile.word", TPILE_WORD /* ( -- ) emits word token prefix indicating the word type; refuses a symbol when not transpiling */
    .word XT_TPILE, XT_FETCH, XT_DOCONDBRANCH, 10f
        .word XT_FALSE, XT_TPILE_DATAQ, XT_STORE
        .word XT_TPILE_KIND, XT_FLAGDOTCOLON, XT_EQUAL, XT_DOCONDBRANCH, 2f
            STRING "WW"
            .word XT_TYPE, XT_DOBRANCH, 1f
2:      .word XT_TPILE_KIND, XT_FLAGDOTIMMED, XT_EQUAL, XT_DOCONDBRANCH, 3f
            STRING "WI"
            .word XT_TYPE, XT_DOBRANCH, 1f
3:      .word XT_TPILE_KIND, XT_FLAGDOTVAR, XT_EQUAL, XT_DOCONDBRANCH, 4f
            STRING "WV"
            .word XT_TYPE, XT_DOBRANCH, 1f
4:      .word XT_TPILE_KIND, XT_FLAGDOTCON, XT_EQUAL, XT_DOCONDBRANCH, 5f
            STRING "WC"
            .word XT_TYPE, XT_DOBRANCH, 1f
5:      .word XT_TPILE_KIND, XT_FLAGDOTVALUE, XT_EQUAL, XT_DOCONDBRANCH, 6f
            STRING "WU"
            .word XT_TYPE, XT_DOBRANCH, 1f
6:      .word XT_TPILE_KIND, XT_FLAGDOTDEFER, XT_EQUAL, XT_DOCONDBRANCH, 7f
            STRING "WF"
            .word XT_TYPE, XT_DOBRANCH, 1f
7:      .word XT_TPILE_KIND, XT_FLAGDOTCODE, XT_EQUAL, XT_DOCONDBRANCH, 8f
            STRING "WD"
            .word XT_TYPE, XT_DOBRANCH, 1f
8:      .word XT_TPILE_KIND, XT_FLAGDOTUSER, XT_EQUAL, XT_DOCONDBRANCH, 9f
            STRING "WR"
            .word XT_TYPE, XT_DOBRANCH, 1f
9:      /* otherwise */
            STRING "W?"
            .word XT_TYPE
            .word XT_DOBRANCH, 1f
10: /* not transpiling: a symbol is a value Forth cannot know. Refuse it here,
       before the defining word makes its header (constant, value, nvariable,
       user), so no half-built word is left. A defer (xdefer) takes it as 0:
       unset, see tpile.default. catch restores the stack. */
    .word XT_TPILE_TOS_SYMBOLQ, XT_DOCONDBRANCH, 1f
    .word XT_TPILE_KIND, XT_FLAGDOTDEFER, XT_EQUAL, XT_ZEROEQUAL, XT_DOCONDBRANCH, 1f
        .word XT_FALSE, XT_DOTO, XT_TPILE_TOS_SYMBOLQ
        .word XT_DOLITERAL, ETPSYM, XT_THROW
1:   .word XT_EXIT
END TPILE_WORD

NOCOLON "tpile.name", TPILE_NAME /* ( s -- s ) called from header to append the word name to the word token prefix */
    .word XT_TPILE, XT_FETCH, XT_DOCONDBRANCH, 1f
        .word XT_2DUP, XT_BOUNDS
        .word XT_QDOCHECK,XT_DOCONDBRANCH, 1f
            .word XT_DODO
2:          .word XT_I, XT_CFETCH, XT_2XDOT
            .word XT_DOLOOP, 2b
        .word XT_SPACE
1:  .word XT_EXIT
END TPILE_NAME

NOCOLON "tpile.noname", TPILE_NOCOLON /* ( -- ) emits noname word token prefix */
    .word XT_TPILE, XT_FETCH, XT_DOCONDBRANCH, 1f
        .word XT_FALSE, XT_TPILE_DATAQ, XT_STORE
        STRING "WN"
        .word XT_TYPE
1:   .word XT_EXIT
END TPILE_NOCOLON

NOCOLON "tpile.wxt", TPILE_WXT /* ( -- ) called after word token is emitted, emits XT token of current word */
    .word XT_TPILE, XT_FETCH, XT_DOCONDBRANCH, 1f
        .word XT_DOLITERAL, 88, XT_EMIT /* X */
        .word XT_DP, XT_8XDOT, XT_SPACE
1:   .word XT_EXIT
END TPILE_WXT

NOCOLON "tpile.end", TPILE_END /* ( -- ) called by semicolon to emit end of word token */
    .word XT_TPILE, XT_FETCH, XT_DOCONDBRANCH, 1f
        STRING "END "
        .word XT_TYPE
1:  .word XT_EXIT
END TPILE_END

NOCOLON "tpile.xt", TPILE_XT /* ( xt -- ) called when XT is compiled, emits XT token */
    .word XT_TPILE, XT_FETCH, XT_DOCONDBRANCH, 1f
        .word XT_DUP, XT_DOLITERAL, PFA_DODATA, XT_EQUAL, XT_DOCONDBRANCH, 2f
            .word XT_TRUE, XT_TPILE_DATAQ, XT_STORE
2:      .word XT_DOLITERAL, 88, XT_EMIT /* X */
        .word XT_8XDOT, XT_SPACE
        .word XT_EXIT
1:  .word XT_DROP, XT_EXIT
END TPILE_XT

NOCOLON "tpile.lit", TPILE_LIT /* ( x | s -- x | 0 ) called when literal value is compiled, emits literal token; a symbol throws ETPSYM when not transpiling */
    .word XT_TPILE, XT_FETCH, XT_DOCONDBRANCH, 3f
        .word XT_TPILE_TOS_SYMBOLQ, XT_DOCONDBRANCH, 2f
            # TOS should have the symbol string
            .word XT_DOLITERAL, 94, XT_EMIT /* ^ */
            .word XT_TPILE_SYM
            .word XT_FALSE, XT_DOTO, XT_TPILE_TOS_SYMBOLQ
            # pop the string and store 0 in the dictionary
            .word XT_2DROP, XT_ZERO
            .word XT_DOBRANCH, 1f         
2:      /* else */
            .word XT_DOLITERAL, 35, XT_EMIT /* # */
            .word XT_DUP, XT_UHEXDOT
            .word XT_DOBRANCH, 1f
3:  /* not transpiling: Forth cannot know a symbol's value, so no value is
       right: refuse it, as a compiled symbol does (literal, [char]; the
       defining words are stopped earlier, in tpile.word). xdefer uses
       tpile.default instead (0: unset). catch restores the stack. */
    .word XT_TPILE_TOS_SYMBOLQ, XT_DOCONDBRANCH, 1f
        .word XT_FALSE, XT_DOTO, XT_TPILE_TOS_SYMBOLQ
        .word XT_DOLITERAL, ETPSYM, XT_THROW
1:   .word XT_EXIT
END TPILE_LIT

NOCOLON "tpile.default", TPILE_DEFAULT /* ( xt | s -- xt | 0 ) called by xdefer, emits the default action as an XT or symbol token */
    .word XT_TPILE_TOS_SYMBOLQ, XT_DOCONDBRANCH, 2f
        # TOS is a symbol string (symbol XT_FOO xdefer name): emit it when
        # transpiling, store 0; the flag is cleared even when not transpiling
        .word XT_FALSE, XT_DOTO, XT_TPILE_TOS_SYMBOLQ
        .word XT_TPILE, XT_FETCH, XT_DOCONDBRANCH, 3f
            .word XT_DOLITERAL, 94, XT_EMIT /* ^ */
            .word XT_TPILE_SYM
3:      .word XT_2DROP, XT_ZERO, XT_EXIT
2:  .word XT_DUP, XT_TPILE_XT, XT_EXIT
END TPILE_DEFAULT

NOCOLON "tpile.sym", TPILE_SYM /* ( s -- s ) emit symbol token */
    .word XT_2DUP, XT_BOUNDS, XT_QDOCHECK, XT_DOCONDBRANCH, 1f, XT_DODO
2:      .word XT_I, XT_CFETCH, XT_EMIT
    .word XT_DOLOOP, 2b
    .word XT_SPACE
1:  .word XT_EXIT
END TPILE_SYM

NOCOLON "tpile.blit", TPILE_BLIT /* ( c | s -- c | 0 ) called when literal char is compiled, emits char literal token */
    .word XT_TPILE, XT_FETCH, XT_DOCONDBRANCH, 1f
        .word XT_TPILE_TOS_SYMBOLQ, XT_DOCONDBRANCH, 2f
            # TOS should have the symbol string
            .word XT_DOLITERAL, 96, XT_EMIT /* ` */
            .word XT_TPILE_SYM
            .word XT_FALSE, XT_DOTO, XT_TPILE_TOS_SYMBOLQ
            # pop the string and store 0 in the dictionary
            .word XT_2DROP, XT_ZERO
            .word XT_DOBRANCH, 1f         
2:      /* else */
            .word XT_DOLITERAL, 36, XT_EMIT /* $ */
            .word XT_DUP, XT_UHEXDOT
1:   .word XT_EXIT
END TPILE_BLIT

NOCOLON "tpile.slit", TPILE_SLIT /* ( s -- s ) called when string literal is compiled, emits string token */
    .word XT_TPILE, XT_FETCH, XT_DOCONDBRANCH, 1f
        .word XT_DOLITERAL, 83, XT_EMIT /* S */
        .word XT_2DUP, XT_BOUNDS
        .word XT_QDOCHECK, XT_DOCONDBRANCH, 3f
            .word XT_DODO
2:          .word XT_I, XT_CFETCH, XT_2XDOT
            .word XT_DOLOOP, 2b
3:      .word XT_SPACE
1:  .word XT_EXIT
END TPILE_SLIT

NOCOLON "tpile.fwd", TPILE_FWD /* ( a -- a ) called by >mark, emits forward jump token  */
    .word XT_TPILE, XT_FETCH, XT_DOCONDBRANCH, 1f
        .word XT_DOLITERAL, 70, XT_EMIT /* F */
        .word XT_DUP, XT_8XDOT, XT_SPACE
1:   .word XT_EXIT
END TPILE_FWD

NOCOLON "tpile.back", TPILE_BACK /* ( a -- a ) called by <resolve, emits backward jump token  */
    .word XT_TPILE, XT_FETCH, XT_DOCONDBRANCH, 1f
        .word XT_DOLITERAL, 66, XT_EMIT /* B */
        .word XT_DUP, XT_8XDOT, XT_SPACE
1:   .word XT_EXIT
END TPILE_BACK

NOCOLON "tpile.label", TPILE_LABEL /* ( a -- a ) called by <mark and >resolve, emits label token */
    .word XT_TPILE, XT_FETCH, XT_DOCONDBRANCH, 1f
        .word XT_DOLITERAL, 76, XT_EMIT /* L */
        .word XT_DUP, XT_8XDOT, XT_SPACE
1:   .word XT_EXIT
END TPILE_LABEL
