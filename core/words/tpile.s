# transpiling core/src/tpile.f on 2026/12/30 11:05:20

# SPDX-License-Identifier: GPL-3.0-only

# Emits a stream of tokens when words are compiled. Tokens are converted to
# GAS ITC assembly using XT addresses from the target symbol table (see
# `#transpile` / `--transpile` in tools/amforth-shell.py).
#
# Unsupported constructs:
#
# * :noname : leaves an anonymous RAM XT with no header or symbol; downstream
# words (constant, value, literal, ,) emit it as a raw hex number rather than
# an XT symbol. Use `:~ <name>` (NOCOLON) instead:
# > :~ helper ( n -- n ) 1+ ;
# > : caller ( -- xt ) ['] helper ;
#
# * does> and <builds ... does> : parent words embed arch-specific machine-code
# trampolines (Thumb-2 / PC-relative RV auipc+jalr), and child instantiation
# patches the child's CFA/FFA in RAM after header creation. Use explicit
# words or `{{ ... }}` pass-through instead.
#
# * allot / dallot / align / dalign inside DATA (create / create~) tables :
# emit no tokens (.space / .p2align are not generated). Use `nvariable` or
# `nvariable~` for zeroed RAM buffers, or contiguous pass-through inside
# `create`:
# > create buf  $12 c,
# >     {{ .p2align 2 }}
# >     {{ .space 16 }}
#
# * Runtime-only defining words : `table`/`ntable` (embed raw RAM dp),
# `wordlist` (allocates a RAM wordlist cell), and `:code`/`code` (raw inline
# machine code). Use `create`/`create~` for static tables, or `{{ CODEWORD ... }}`
# pass-through for native words.
#
# * Assembler-only defining macros : `PVALUE`/`NOPVAL`, `UDEFER`, `DVARIABLE`/
# `NODVAR`, and `IMMEDALIAS` have no Forth defining word (`synonym`/`alias`
# only support native code and colon words, not immediate words). Emit them
# with `{{ ... }}` pass-through:
# > {{ PVALUE "vp", VP, vp0
# >    END VP }}
# > {{ IMMEDALIAS "symbol", SYMBOL, LTLTDOLLAR
# >    END SYMBOL }}
#
# * Interpret-time state mutations (`to`, `is`, `!`, `c!`, `2!` outside a colon
# word) : modify target RAM only and emit no assembly. Set static defaults
# with `value` / `value~` / `xdefer`, or run mutations inside a boot word.
#
# Writing transpilable and portable Forth:
#
# * Start each defining word on its own line : the host only recognizes a new
# definition when the line's first token is a word header (`W*`).
#
# * DATA tables (`create` / `create~`) : auto-closed with `END <SYMBOL>` before
# the next defining word or EOF (contiguous `{{ ... }}` lines stay inside the
# table; blank-line-separated pass-through blocks fall outside `END`), so
# standard Forth `create` tables need no `tpile.end`. Supported elements: `,`
# (.word), `c,` (.byte), `s,` (CSTRING), `' word compile,` (XT), and `<<$ SYM ,`
# / `<<$ SYM c,`:
# > create tbl  $12 ,  $5a c,  s" hi" s,  ' dup compile,  <<$ SYM ,
#
# * Explicit `tpile.end` (optional, transpiler-only) : closes a DATA table early
# and clears `tpile.data?`. Needed only if non-defining top-level Forth code
# runs right after a `create` table (so any `,`/`c,`/`s,` it performs won't
# keep appending to the table) or to close `END` right before an adjacent
# `{{ ... }}` block without a separating blank line. Note: `tpile.end` lives
# in `no-wordlist` and only exists when `WANT_TRANSPILER == YES`, so omit it
# in files meant to load outside `+tpile`:
# > create tbl  $12 ,  $34 ,  tpile.end
# > {{ IMMEDALIAS "foo", FOO, BAR
# >    END FOO }}
#
# * Use `[']` (or `xliteral`) for XT literals, never `[ ' word literal ]` :
# `literal` emits a raw target hex address (`#...`), whereas `[']` emits a
# symbolic XT (`XT_DOXLITERAL, XT_WORD`). Use `[ ' word compile, ]` or
# `<<$ XT_WORD execute` to compile a direct call.
#
# * Use `xdefer` when a deferred word needs a default action : `defer foo`
# emits `DEFER "foo", FOO, 0`. `xdefer` accepts an earlier XT or a forward
# symbol:
# > ' dup xdefer my-def
# > <<$ XT_LATER xdefer my-fwd-def
#
# * Immediate words : both `:immed`/`:immed~` and trailing `immediate` after
# `:` / `:~` are supported (colon words only):
# > : my-if ( -- ) postpone if ; immediate
#
# * `user` takes an integer index `0..USER_VARS-1` (not a `<<$` symbol):
# > 3 user my-uvar
#
# * Guard optional config features with GAS `{{ .if ... }}` rather than
# Forth-time `[if]`/`[else]`/`[then]` or `||` : Forth-time conditionals
# evaluate against the QEMU build used for transpiling and bake that single
# config into the generated `.s` file:
# > {{ .if WANT_DEBUGGER == YES }}  dup  {{ .endif }}
#
# * Use `<<$ NAME` for assembler/linker symbols (`.equ`, `RAM_*`, `USER_*`,
# error codes `E*`, forward `XT_*`) instead of hardcoded numeric addresses.

# ================================================================================
# variable tpile ( -- f ) \ transpiling status
# ================================================================================
VARIABLE "tpile", TPILE /* ( -- f ) transpiling status */
END TPILE

# ===========================================================================================================
# <<$ XT_ORDERDOTONLY value~ tpile.saved.order ( -- xt ) \ +tpile saved cfg-order XT to be restored by -tpile
# ===========================================================================================================
NOVAL "tpile.saved.order", TPILEDOTSAVEDDOTORDER, XT_ORDERDOTONLY /* ( -- xt ) +tpile saved cfg-order XT to be restored by -tpile */
END TPILEDOTSAVEDDOTORDER

# ================================================================================
# variable tpile.data? ( -- f ) \ currently compiling DATA
# ================================================================================
VARIABLE "tpile.data?", TPILEDOTDATAQ /* ( -- f ) currently compiling DATA */
END TPILEDOTDATAQ

# ================================================================================
# : +tpile ( -- ) \ enable transpiling during compilation
# ================================================================================
COLON "+tpile", PLUSTPILE /* ( -- ) enable transpiling during compilation */
/*
   Also switches to RAM compilation (>ram) since the compiled result may not be valid.
   For example the transpiler cannot resolve symbols, it can just pass them through.
*/
    # false tpile.data? !
    .word XT_FALSE, XT_TPILEDOTDATAQ, XT_STORE
    # \ switch to RAM dictionary
    # >ram
    .word XT_TO_RAM
    # \ save cfg-order and set it to nonly
    # ['] cfg-order defer@ to tpile.saved.order nonly
    .word XT_DOXLITERAL, XT_CFG_ORDER, XT_DEFER_FETCH, XT_DOTO, XT_TPILEDOTSAVEDDOTORDER, XT_NONLY
    # true tpile ! ;
    .word XT_TRUE, XT_TPILE, XT_STORE, XT_EXIT
END PLUSTPILE

# ================================================================================
# : -tpile ( -- ) \ disable transpiling during compilation
# ================================================================================
COLON "-tpile", MINUSTPILE /* ( -- ) disable transpiling during compilation */
    # \ restore saved cfg-order
    # tpile.saved.order ['] cfg-order defer!
    .word XT_TPILEDOTSAVEDDOTORDER, XT_DOXLITERAL, XT_CFG_ORDER, XT_DEFER_STORE
    # false tpile ! ;
    .word XT_FALSE, XT_TPILE, XT_STORE, XT_EXIT
END MINUSTPILE

# ================================================================================
# 0 value~ tpile.tos.symbol? ( -- f ) \ indicates that a symbol was pushed stack
# ================================================================================
NOVAL "tpile.tos.symbol?", TPILEDOTTOSDOTSYMBOLQ, 0x0 /* ( -- f ) indicates that a symbol was pushed stack */
END TPILEDOTTOSDOTSYMBOLQ

# ================================================================================
# :~ tpile.sym ( s -- s ) \ emit symbol token
# ================================================================================
NOCOLON "tpile.sym", TPILEDOTSYM /* ( s -- s ) emit symbol token */
    # dup if 2dup type space then ;
    .word XT_DUP, XT_DOCONDBRANCH, 1f, XT_2DUP, XT_TYPE, XT_SPACE
1:  .word XT_EXIT
END TPILEDOTSYM

# ================================================================================
# :~ tpile.kind ( -- f ) \ word-type flags with flag.init masked off
# ================================================================================
NOCOLON "tpile.kind", TPILEDOTKIND /* ( -- f ) word-type flags with flag.init masked off */
    # flag.header flag.init invert and ;
    .word XT_FLAGDOTHEADER, XT_FLAGDOTINIT, XT_INVERT, XT_AND, XT_EXIT
END TPILEDOTKIND

# ==============================================================================================================
# :~ tpile.word ( -- ) \ emits word token prefix indicating the word type; refuses a symbol when not transpiling
# ==============================================================================================================
NOCOLON "tpile.word", TPILEDOTWORD /* ( -- ) emits word token prefix indicating the word type; refuses a symbol when not transpiling */
    # tpile @ if
    .word XT_TPILE, XT_FETCH, XT_DOCONDBRANCH, 1f
        # false tpile.data? !
        .word XT_FALSE, XT_TPILEDOTDATAQ, XT_STORE
        # tpile.kind case
        .word XT_TPILEDOTKIND
            # flag.colon of ." WW" endof
            .word XT_FLAGDOTCOLON, XT_OVER, XT_EQUAL, XT_DOCONDBRANCH, 2f, XT_DROP
            STRING "WW"
            .word XT_TYPE, XT_DOBRANCH, 3f
2:
            # flag.immed of ." WI" endof
            .word XT_FLAGDOTIMMED, XT_OVER, XT_EQUAL, XT_DOCONDBRANCH, 4f, XT_DROP
            STRING "WI"
            .word XT_TYPE, XT_DOBRANCH, 3f
4:
            # flag.var   of ." WV" endof
            .word XT_FLAGDOTVAR, XT_OVER, XT_EQUAL, XT_DOCONDBRANCH, 5f, XT_DROP
            STRING "WV"
            .word XT_TYPE, XT_DOBRANCH, 3f
5:
            # flag.con   of ." WC" endof
            .word XT_FLAGDOTCON, XT_OVER, XT_EQUAL, XT_DOCONDBRANCH, 6f, XT_DROP
            STRING "WC"
            .word XT_TYPE, XT_DOBRANCH, 3f
6:
            # flag.value of ." WL" endof
            .word XT_FLAGDOTVALUE, XT_OVER, XT_EQUAL, XT_DOCONDBRANCH, 7f, XT_DROP
            STRING "WL"
            .word XT_TYPE, XT_DOBRANCH, 3f
7:
            # flag.defer of ." WF" endof
            .word XT_FLAGDOTDEFER, XT_OVER, XT_EQUAL, XT_DOCONDBRANCH, 8f, XT_DROP
            STRING "WF"
            .word XT_TYPE, XT_DOBRANCH, 3f
8:
            # flag.code  of ." WD" endof
            .word XT_FLAGDOTCODE, XT_OVER, XT_EQUAL, XT_DOCONDBRANCH, 9f, XT_DROP
            STRING "WD"
            .word XT_TYPE, XT_DOBRANCH, 3f
9:
            # flag.user  of ." WU" endof
            .word XT_FLAGDOTUSER, XT_OVER, XT_EQUAL, XT_DOCONDBRANCH, 10f, XT_DROP
            STRING "WU"
            .word XT_TYPE, XT_DOBRANCH, 3f
10:
            # flag.alias of ." WA" endof
            .word XT_FLAGDOTALIAS, XT_OVER, XT_EQUAL, XT_DOCONDBRANCH, 11f, XT_DROP
            STRING "WA"
            .word XT_TYPE, XT_DOBRANCH, 3f
11:
            # ." W?"
            STRING "W?"
            .word XT_TYPE
        # endcase
        .word XT_DROP
3:
    # else
    .word XT_DOBRANCH, 12f
1:
        # \ not transpiling: a symbol is a value Forth cannot know. Refuse it here,
        # \ before the defining word makes its header (constant, value, nvariable,
        # \ user), so no half-built word is left. A defer (xdefer) takes it as 0:
        # \ unset, see tpile.default. catch restores the stack.
        # tpile.tos.symbol? if
        .word XT_TPILEDOTTOSDOTSYMBOLQ, XT_DOCONDBRANCH, 12f
            # tpile.kind flag.defer <> if
            .word XT_TPILEDOTKIND, XT_FLAGDOTDEFER, XT_NOTEQUAL, XT_DOCONDBRANCH, 12f
                # false to tpile.tos.symbol?
                .word XT_FALSE, XT_DOTO, XT_TPILEDOTTOSDOTSYMBOLQ
                # <<$ ETPSYM throw
                .word XT_DOLITERAL, ETPSYM, XT_THROW
            # then
12:     # then
    # then ;
    .word XT_EXIT
END TPILEDOTWORD

# ==============================================================================================
# :~ tpile.name ( s -- s ) \ called from header to append the word name to the word token prefix
# ==============================================================================================
NOCOLON "tpile.name", TPILEDOTNAME /* ( s -- s ) called from header to append the word name to the word token prefix */
    # tpile @ if
    .word XT_TPILE, XT_FETCH, XT_DOCONDBRANCH, 1f
        # 2dup bounds ?do
        .word XT_2DUP, XT_BOUNDS, XT_QDOCHECK, XT_DOCONDBRANCH, 2f, XT_DODO
3:
            # i c@ 2x.
            .word XT_I, XT_CFETCH, XT_2XDOT
        # loop
        .word XT_DOLOOP, 3b
2:
        # space
        .word XT_SPACE
    # then ;
1:  .word XT_EXIT
END TPILEDOTNAME

# ==============================================================================================
# :~ tpile.noword ( -- ) \ emits noname word token prefix; refuses a symbol when not transpiling
# ==============================================================================================
NOCOLON "tpile.noword", TPILEDOTNOWORD /* ( -- ) emits noname word token prefix; refuses a symbol when not transpiling */
    # tpile @ if
    .word XT_TPILE, XT_FETCH, XT_DOCONDBRANCH, 1f
        # false tpile.data? !
        .word XT_FALSE, XT_TPILEDOTDATAQ, XT_STORE
        # tpile.kind case
        .word XT_TPILEDOTKIND
            # flag.colon of ." Ww" endof
            .word XT_FLAGDOTCOLON, XT_OVER, XT_EQUAL, XT_DOCONDBRANCH, 2f, XT_DROP
            STRING "Ww"
            .word XT_TYPE, XT_DOBRANCH, 3f
2:
            # flag.immed of ." Wi" endof
            .word XT_FLAGDOTIMMED, XT_OVER, XT_EQUAL, XT_DOCONDBRANCH, 4f, XT_DROP
            STRING "Wi"
            .word XT_TYPE, XT_DOBRANCH, 3f
4:
            # flag.var   of ." Wv" endof
            .word XT_FLAGDOTVAR, XT_OVER, XT_EQUAL, XT_DOCONDBRANCH, 5f, XT_DROP
            STRING "Wv"
            .word XT_TYPE, XT_DOBRANCH, 3f
5:
            # flag.con   of ." Wc" endof
            .word XT_FLAGDOTCON, XT_OVER, XT_EQUAL, XT_DOCONDBRANCH, 6f, XT_DROP
            STRING "Wc"
            .word XT_TYPE, XT_DOBRANCH, 3f
6:
            # flag.value of ." Wl" endof
            .word XT_FLAGDOTVALUE, XT_OVER, XT_EQUAL, XT_DOCONDBRANCH, 7f, XT_DROP
            STRING "Wl"
            .word XT_TYPE, XT_DOBRANCH, 3f
7:
            # flag.code  of ." Wd" endof
            .word XT_FLAGDOTCODE, XT_OVER, XT_EQUAL, XT_DOCONDBRANCH, 8f, XT_DROP
            STRING "Wd"
            .word XT_TYPE, XT_DOBRANCH, 3f
8:
            # ." W?"
            STRING "W?"
            .word XT_TYPE
        # endcase
        .word XT_DROP
3:
    # else
    .word XT_DOBRANCH, 9f
1:
        # tpile.tos.symbol? if
        .word XT_TPILEDOTTOSDOTSYMBOLQ, XT_DOCONDBRANCH, 9f
            # tpile.kind flag.defer <> if
            .word XT_TPILEDOTKIND, XT_FLAGDOTDEFER, XT_NOTEQUAL, XT_DOCONDBRANCH, 9f
                # false to tpile.tos.symbol?
                .word XT_FALSE, XT_DOTO, XT_TPILEDOTTOSDOTSYMBOLQ
                # <<$ ETPSYM throw
                .word XT_DOLITERAL, ETPSYM, XT_THROW
            # then
9:      # then
    # then ;
    .word XT_EXIT
END TPILEDOTNOWORD

# ========================================================================================
# :~ tpile.wxt ( -- ) \ called after word token is emitted, emits XT token of current word
# ========================================================================================
NOCOLON "tpile.wxt", TPILEDOTWXT /* ( -- ) called after word token is emitted, emits XT token of current word */
    # tpile @ if
    .word XT_TPILE, XT_FETCH, XT_DOCONDBRANCH, 1f
        # [char] X emit
        .word XT_DOLITERAL, 0x58, XT_EMIT
        # dp 8x. space
        .word XT_DP, XT_8XDOT, XT_SPACE
    # then ;
1:  .word XT_EXIT
END TPILEDOTWXT

# ================================================================================
# :~ tpile.end ( -- ) \ called by semicolon to emit end of word token
# ================================================================================
NOCOLON "tpile.end", TPILEDOTEND /* ( -- ) called by semicolon to emit end of word token */
    # tpile @ if
    .word XT_TPILE, XT_FETCH, XT_DOCONDBRANCH, 1f
        # false tpile.data? !
        .word XT_FALSE, XT_TPILEDOTDATAQ, XT_STORE
        # ." END "
        STRING "END "
        .word XT_TYPE
    # then ;
1:  .word XT_EXIT
END TPILEDOTEND

# ======================================================================================
# :~ tpile.immed ( -- ) \ called by immediate to mark the preceding colon word immediate
# ======================================================================================
NOCOLON "tpile.immed", TPILEDOTIMMED /* ( -- ) called by immediate to mark the preceding colon word immediate */
    # tpile @ if
    .word XT_TPILE, XT_FETCH, XT_DOCONDBRANCH, 1f
        # ." IMMED "
        STRING "IMMED "
        .word XT_TYPE
    # then ;
1:  .word XT_EXIT
END TPILEDOTIMMED

# ================================================================================
# :~ tpile.xt ( xt -- ) \ called when XT is compiled, emits XT token
# ================================================================================
NOCOLON "tpile.xt", TPILEDOTXT /* ( xt -- ) called when XT is compiled, emits XT token */
    # tpile @ if
    .word XT_TPILE, XT_FETCH, XT_DOCONDBRANCH, 1f
        # dup <<$ PFA_DODATA = if
        .word XT_DUP, XT_DOLITERAL, PFA_DODATA, XT_EQUAL, XT_DOCONDBRANCH, 2f
            # true tpile.data? !
            .word XT_TRUE, XT_TPILEDOTDATAQ, XT_STORE
        # then
2:      # [char] X emit
        .word XT_DOLITERAL, 0x58, XT_EMIT
        # 8x. space
        .word XT_8XDOT, XT_SPACE
    # else
    .word XT_DOBRANCH, 3f
1:
        # drop
        .word XT_DROP
    # then ;
3:  .word XT_EXIT
END TPILEDOTXT

# =========================================================================================================================================
# :~ tpile.lit ( x | s -- x | 0 ) \ called when literal value is compiled, emits literal token; a symbol throws ETPSYM when not transpiling
# =========================================================================================================================================
NOCOLON "tpile.lit", TPILEDOTLIT /* ( x | s -- x | 0 ) called when literal value is compiled, emits literal token; a symbol throws ETPSYM when not transpiling */
    # tpile @ if
    .word XT_TPILE, XT_FETCH, XT_DOCONDBRANCH, 1f
        # tpile.tos.symbol? if
        .word XT_TPILEDOTTOSDOTSYMBOLQ, XT_DOCONDBRANCH, 2f
            # \ TOS should have the symbol string
            # [char] ^ emit
            .word XT_DOLITERAL, 0x5E, XT_EMIT
            # tpile.sym
            .word XT_TPILEDOTSYM
            # false to tpile.tos.symbol?
            .word XT_FALSE, XT_DOTO, XT_TPILEDOTTOSDOTSYMBOLQ
            # \ pop the string and store 0 in the dictionary
            # 2drop 0
            .word XT_2DROP, XT_ZERO
        # else
        .word XT_DOBRANCH, 3f
2:
            # [char] # emit
            .word XT_DOLITERAL, 0x23, XT_EMIT
            # dup uhex.
            .word XT_DUP, XT_UHEXDOT
        # then
3:  # else
    .word XT_DOBRANCH, 4f
1:
        # \ not transpiling: Forth cannot know a symbol's value, so no value is
        # \ right: refuse it, as a compiled symbol does (literal, [char]; the
        # \ defining words are stopped earlier, in tpile.word). xdefer uses
        # \ tpile.default instead (0: unset). catch restores the stack.
        # tpile.tos.symbol? if
        .word XT_TPILEDOTTOSDOTSYMBOLQ, XT_DOCONDBRANCH, 4f
            # false to tpile.tos.symbol?
            .word XT_FALSE, XT_DOTO, XT_TPILEDOTTOSDOTSYMBOLQ
            # <<$ ETPSYM throw
            .word XT_DOLITERAL, ETPSYM, XT_THROW
        # then
4:  # then ;
    .word XT_EXIT
END TPILEDOTLIT

# ===========================================================================================================
# :~ tpile.default ( xt | s -- xt | 0 ) \ called by xdefer, emits the default action as an XT or symbol token
# ===========================================================================================================
NOCOLON "tpile.default", TPILEDOTDEFAULT /* ( xt | s -- xt | 0 ) called by xdefer, emits the default action as an XT or symbol token */
    # tpile.tos.symbol? if
    .word XT_TPILEDOTTOSDOTSYMBOLQ, XT_DOCONDBRANCH, 1f
        # \ TOS is a symbol string (<<$ XT_FOO xdefer name): emit it when
        # \ transpiling, store 0; the flag is cleared even when not transpiling
        # false to tpile.tos.symbol?
        .word XT_FALSE, XT_DOTO, XT_TPILEDOTTOSDOTSYMBOLQ
        # tpile @ if
        .word XT_TPILE, XT_FETCH, XT_DOCONDBRANCH, 2f
            # [char] ^ emit
            .word XT_DOLITERAL, 0x5E, XT_EMIT
            # tpile.sym
            .word XT_TPILEDOTSYM
        # then
2:      # 2drop 0
        .word XT_2DROP, XT_ZERO
    # else
    .word XT_DOBRANCH, 3f
1:
        # dup tpile.xt
        .word XT_DUP, XT_TPILEDOTXT
    # then ;
3:  .word XT_EXIT
END TPILEDOTDEFAULT

# =================================================================================================
# :~ tpile.blit ( c | s -- c | 0 ) \ called when literal char is compiled, emits char literal token
# =================================================================================================
NOCOLON "tpile.blit", TPILEDOTBLIT /* ( c | s -- c | 0 ) called when literal char is compiled, emits char literal token */
    # tpile @ if
    .word XT_TPILE, XT_FETCH, XT_DOCONDBRANCH, 1f
        # tpile.tos.symbol? if
        .word XT_TPILEDOTTOSDOTSYMBOLQ, XT_DOCONDBRANCH, 2f
            # \ TOS should have the symbol string
            # [char] ` emit
            .word XT_DOLITERAL, 0x60, XT_EMIT
            # tpile.sym
            .word XT_TPILEDOTSYM
            # false to tpile.tos.symbol?
            .word XT_FALSE, XT_DOTO, XT_TPILEDOTTOSDOTSYMBOLQ
            # \ pop the string and store 0 in the dictionary
            # 2drop 0
            .word XT_2DROP, XT_ZERO
        # else
        .word XT_DOBRANCH, 1f
2:
            # [char] $ emit
            .word XT_DOLITERAL, 0x24, XT_EMIT
            # dup uhex.
            .word XT_DUP, XT_UHEXDOT
        # then
1:  # then ;
    .word XT_EXIT
END TPILEDOTBLIT

# =====================================================================================
# :~ tpile.slit ( s -- s ) \ called when string literal is compiled, emits string token
# =====================================================================================
NOCOLON "tpile.slit", TPILEDOTSLIT /* ( s -- s ) called when string literal is compiled, emits string token */
    # tpile @ if
    .word XT_TPILE, XT_FETCH, XT_DOCONDBRANCH, 1f
        # [char] S emit
        .word XT_DOLITERAL, 0x53, XT_EMIT
        # 2dup bounds ?do
        .word XT_2DUP, XT_BOUNDS, XT_QDOCHECK, XT_DOCONDBRANCH, 2f, XT_DODO
3:
            # i c@ 2x.
            .word XT_I, XT_CFETCH, XT_2XDOT
        # loop
        .word XT_DOLOOP, 3b
2:
        # space
        .word XT_SPACE
    # then ;
1:  .word XT_EXIT
END TPILEDOTSLIT

# ================================================================================
# :~ tpile.fwd ( a -- a ) \ called by >mark, emits forward jump token
# ================================================================================
NOCOLON "tpile.fwd", TPILEDOTFWD /* ( a -- a ) called by >mark, emits forward jump token */
    # tpile @ if
    .word XT_TPILE, XT_FETCH, XT_DOCONDBRANCH, 1f
        # [char] F emit
        .word XT_DOLITERAL, 0x46, XT_EMIT
        # dup 8x. space
        .word XT_DUP, XT_8XDOT, XT_SPACE
    # then ;
1:  .word XT_EXIT
END TPILEDOTFWD

# ================================================================================
# :~ tpile.back ( a -- a ) \ called by <resolve, emits backward jump token
# ================================================================================
NOCOLON "tpile.back", TPILEDOTBACK /* ( a -- a ) called by <resolve, emits backward jump token */
    # tpile @ if
    .word XT_TPILE, XT_FETCH, XT_DOCONDBRANCH, 1f
        # [char] B emit
        .word XT_DOLITERAL, 0x42, XT_EMIT
        # dup 8x. space
        .word XT_DUP, XT_8XDOT, XT_SPACE
    # then ;
1:  .word XT_EXIT
END TPILEDOTBACK

# ================================================================================
# :~ tpile.label ( a -- a ) \ called by <mark and >resolve, emits label token
# ================================================================================
NOCOLON "tpile.label", TPILEDOTLABEL /* ( a -- a ) called by <mark and >resolve, emits label token */
    # tpile @ if
    .word XT_TPILE, XT_FETCH, XT_DOCONDBRANCH, 1f
        # [char] L emit
        .word XT_DOLITERAL, 0x4C, XT_EMIT
        # dup 8x. space
        .word XT_DUP, XT_8XDOT, XT_SPACE
    # then ;
1:  .word XT_EXIT
END TPILEDOTLABEL

# ======================================================================================================================
# :immed <<$ ( "name" -- s ) ( C: "name" -- ) \ emits assembler symbol token into transpiler output, compiles as a throw
# ======================================================================================================================
IMMED "<<$", LTLTDOLLAR /* ( "name" -- s ) ( C: "name" -- ) emits assembler symbol token into transpiler output, compiles as a throw */
/*
   Defined last so self-transpiling this file does not shadow the active
   immediate `<<$` word while compiling tpile.word, tpile.xt, and tpile.lit.
   Only useful for source code that is to be transpiled since amforth does not have access to assembler symbols.
   To protect user from using the (invalid) compilation result that the transpiler produces, it is compiled as a throw.
   In interpreter mode pushed the name to data stack as a string, so that it can be potentially picked up by definition
   words like constant, value or comma (,) when transpiling. When not transpiling it is basically parse-name.
*/
    # parse-name
    .word XT_PARSENAME
    # state @ if
    .word XT_STATE, XT_FETCH, XT_DOCONDBRANCH, 1f
        # \ in compiler mode
        # [compile] (literal)
        .word XT_COMPILE, XT_DOLITERAL
        # tpile @ if
        .word XT_TPILE, XT_FETCH, XT_DOCONDBRANCH, 2f
            # [char] ^ emit
            .word XT_DOLITERAL, 0x5E, XT_EMIT
            # tpile.sym
            .word XT_TPILEDOTSYM
        # then
2:      # 2drop
        .word XT_2DROP
        # \ Compile as ETPSYM throw to prevent this version of the word being compiled from running,
        # \ instead the transpiled version of the word must be used.
        # \ Need to make sure transpiling is off while compiling the throw to not spoil transpiler output.
        # \ We already compiled XT_DOLITERAL above so we just need to append the ETPSYM literal to it.
        # tpile @ false tpile !
        .word XT_TPILE, XT_FETCH, XT_FALSE, XT_TPILE, XT_STORE
        # <<$ ETPSYM , [compile] throw
        .word XT_DOLITERAL, ETPSYM, XT_COMMA, XT_COMPILE, XT_THROW
        # tpile !
        .word XT_TPILE, XT_STORE
    # else
    .word XT_DOBRANCH, 3f
1:
        # \ in interpreter mode mark the TOS as symbol and leave it there
        # true to tpile.tos.symbol?
        .word XT_TRUE, XT_DOTO, XT_TPILEDOTTOSDOTSYMBOLQ
    # then ;
3:  .word XT_EXIT
END LTLTDOLLAR


IMMEDALIAS "symbol", SYMBOL, LTLTDOLLAR /* ( "name" -- s ) ( C: "name" -- ) alias for <<$ */
END SYMBOL

