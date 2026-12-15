# SPDX-License-Identifier: GPL-3.0-only

# Hand edit after transpiling (redo it after any new transpile): the
# transpiler wrote four core words as RAM_SIZE+<number> (unresolved
# addresses, image and --sym-file did not match); replaced with
# XT_GREATERZERO (0>), XT_DEFER_FETCH (defer@), XT_DOTO (to, 2x) and
# XT_TO_IN (>in, 3x).
# Also by hand: the /* ( stack ) description */ on each word line, for the
# reference card (the transpiler does not write them).
# And: parse-next and skip-if-block made headerless (COLON -> NOCOLON).

# condcomp.frt: conditional compilation and interpretation loops
# (Forth 2012 tools extension). [defined] and [undefined] are in
# core/words/immediate.s.
# 
# flag [if] ... [else] ... [then]   either branch may span lines
# limit index [do] ... [loop]       interpreted loop: the whole loop on one
# limit index [do] ... n [+loop]    line; [i] [j] give the indexes;
# [+loop]: positive step only
# 
# Skipping goes word by word and does not know comments: a [if], [else] or
# [then] inside a \ or ( ) comment in a skipped branch counts as a real one
# (as in Forth 2012). Case: matching follows WANT_IGNORECASE (compare),
# like the interpreter.
# 
# Lines skipped by [if] / [else] are read here by refill, so they never
# return to quit and get no " ok" prompt. When reading from the terminal,
# parse-next prints it before reading the next line, as quit does, so
# amforth-shell sees an answer for each line. In a file loaded with
# fs.included nothing is printed. (snag 14)

# ================================================================================
# : parse-next ( -- addr len )
# ================================================================================
NOCOLON "parse-next", PARSEMINUSNEXT /* ( -- addr len ) next word of the input, reading more lines when the current one is used up */
    # begin
1:  # parse-name dup 0> if exit then
    .word XT_PARSENAME, XT_DUP, XT_GREATERZERO, XT_DOCONDBRANCH, 2f, XT_FINISH
2: 
    # 2drop
    .word XT_2DROP
    # ['] refill defer@ ['] refill-tib = if .ok then
    .word XT_DOXLITERAL, XT_REFILL, XT_DEFER_FETCH, XT_DOXLITERAL, XT_REFILLTIB, XT_EQUAL, XT_DOCONDBRANCH, 3f, XT_PROMPTOK
3: 
    # refill drop
    .word XT_REFILL, XT_DROP
    # again
    .word XT_DOBRANCH, 1b
    # ;
    .word XT_EXIT
END PARSEMINUSNEXT

# ================================================================================
# : skip-if-block ( -- )
# ================================================================================
NOCOLON "skip-if-block", SKIPMINUSIFMINUSBLOCK /* ( -- ) skip input words, across lines, to the matching [else] or [then] */
    # 1 >r
    .word XT_ONE, XT_TO_R
    # begin
1:  # parse-next
    .word XT_PARSEMINUSNEXT
    # 2dup s" [if]" compare 0= if 2drop r> 1+ >r else
    .word XT_2DUP
    STRING "[if]"
    .word XT_COMPARE, XT_ZEROEQUAL, XT_DOCONDBRANCH, 2f, XT_2DROP, XT_R_FROM, XT_1PLUS, XT_TO_R, XT_DOBRANCH, 3f
2: 
    # 2dup s" [then]" compare 0= if 2drop r> 1- dup >r 0= if rdrop exit then else
    .word XT_2DUP
    STRING "[then]"
    .word XT_COMPARE, XT_ZEROEQUAL, XT_DOCONDBRANCH, 4f, XT_2DROP, XT_R_FROM, XT_1MINUS, XT_DUP, XT_TO_R, XT_ZEROEQUAL, XT_DOCONDBRANCH, 5f, XT_RDROP, XT_FINISH
5:  .word XT_DOBRANCH, 3f
4: 
    # 2dup s" [else]" compare 0= if 2drop r@ 1 = if rdrop exit then else
    .word XT_2DUP
    STRING "[else]"
    .word XT_COMPARE, XT_ZEROEQUAL, XT_DOCONDBRANCH, 6f, XT_2DROP, XT_R_FETCH, XT_ONE, XT_EQUAL, XT_DOCONDBRANCH, 7f, XT_RDROP, XT_FINISH
7:  .word XT_DOBRANCH, 3f
6: 
    # 2drop then then then
    .word XT_2DROP
3: 
    # again
    .word XT_DOBRANCH, 1b
    # ;
    .word XT_EXIT
END SKIPMINUSIFMINUSBLOCK


# ================================================================================
# :immed [then] ;
# ================================================================================
IMMED "[then]", LBRACKTHENRBRACK /* ( -- ) end of a [if] ... [else] ... [then] block; does nothing */
.word XT_EXIT
END LBRACKTHENRBRACK
# ================================================================================
# :immed [else] skip-if-block ;
# ================================================================================
IMMED "[else]", LBRACKELSERBRACK /* ( -- ) skip input to the matching [then] */
.word XT_SKIPMINUSIFMINUSBLOCK, XT_EXIT
END LBRACKELSERBRACK
# ================================================================================
# :immed [if] 0= if skip-if-block then ;
# ================================================================================
IMMED "[if]", LBRACKIFRBRACK /* ( flag -- ) if flag is false, skip input to the matching [else] or [then] */
.word XT_ZEROEQUAL, XT_DOCONDBRANCH, 1f, XT_SKIPMINUSIFMINUSBLOCK
1: .word XT_EXIT
END LBRACKIFRBRACK

# ================================================================================
# #32 nvariable [do]-stack                \ 32 cells
# ================================================================================
NVARIABLE "[do]-stack", LBRACKDORBRACKMINUSSTACK, 32 /* ( -- addr ) 32 cells: index, limit and >in of each open [do] loop */
/*
   [do] stack: index, limit and >in of each open loop, 3 cells per level
*/
END LBRACKDORBRACKMINUSSTACK
# ================================================================================
# 0 value [do]-sp                         \ next free slot; 0 at every start
# ================================================================================
VALUE "[do]-sp", LBRACKDORBRACKMINUSSP, 0x0 /* ( -- n ) cells in use on [do]-stack; 0 at every start */
END LBRACKDORBRACKMINUSSP

# ================================================================================
# : [do]-push ( n -- ) [do]-sp cells [do]-stack + ! [do]-sp 1+ to [do]-sp ;
# ================================================================================
COLON "[do]-push", LBRACKDORBRACKMINUSPUSH /* ( n -- ) push n onto [do]-stack */
.word XT_LBRACKDORBRACKMINUSSP, XT_CELLS, XT_LBRACKDORBRACKMINUSSTACK, XT_PLUS, XT_STORE, XT_LBRACKDORBRACKMINUSSP, XT_1PLUS, XT_DOTO, XT_LBRACKDORBRACKMINUSSP, XT_EXIT
END LBRACKDORBRACKMINUSPUSH
# ================================================================================
# : [do]-pop ( -- n ) [do]-sp 1- dup to [do]-sp cells [do]-stack + @ ;
# ================================================================================
COLON "[do]-pop", LBRACKDORBRACKMINUSPOP /* ( -- n ) pop n from [do]-stack */
.word XT_LBRACKDORBRACKMINUSSP, XT_1MINUS, XT_DUP, XT_DOTO, XT_LBRACKDORBRACKMINUSSP, XT_CELLS, XT_LBRACKDORBRACKMINUSSTACK, XT_PLUS, XT_FETCH, XT_EXIT
END LBRACKDORBRACKMINUSPOP

# ================================================================================
# :immed [do] ( limit index -- )
# ================================================================================
IMMED "[do]", LBRACKDORBRACK /* ( limit index -- ) start an interpreted loop; the whole loop must be on one line */
    # [do]-push                             \ index -> slot n
    .word XT_LBRACKDORBRACKMINUSPUSH
    # [do]-push                             \ limit -> slot n+1
    .word XT_LBRACKDORBRACKMINUSPUSH
    # >in @ [do]-push                       \ >in -> slot n+2
    .word XT_TO_IN, XT_FETCH, XT_LBRACKDORBRACKMINUSPUSH
    # ;
    .word XT_EXIT
END LBRACKDORBRACK

# ================================================================================
# :immed [loop]
# ================================================================================
IMMED "[loop]", LBRACKLOOPRBRACK /* ( -- ) add 1 to the index, repeat from after [do] while index < limit */
    # [do]-sp 3 - cells [do]-stack + dup @ 1+ swap !      \ increment index
    .word XT_LBRACKDORBRACKMINUSSP, XT_DOLITERAL, 0x3, XT_MINUS, XT_CELLS, XT_LBRACKDORBRACKMINUSSTACK, XT_PLUS, XT_DUP, XT_FETCH, XT_1PLUS, XT_SWAP, XT_STORE
    # [do]-sp 3 - cells [do]-stack + @                    \ index < limit?
    .word XT_LBRACKDORBRACKMINUSSP, XT_DOLITERAL, 0x3, XT_MINUS, XT_CELLS, XT_LBRACKDORBRACKMINUSSTACK, XT_PLUS, XT_FETCH
    # [do]-sp 2 - cells [do]-stack + @
    .word XT_LBRACKDORBRACKMINUSSP, XT_TWO, XT_MINUS, XT_CELLS, XT_LBRACKDORBRACKMINUSSTACK, XT_PLUS, XT_FETCH
    # < if
    .word XT_LESS, XT_DOCONDBRANCH, 1f
    # [do]-sp 1- cells [do]-stack + @ >in !
    .word XT_LBRACKDORBRACKMINUSSP, XT_1MINUS, XT_CELLS, XT_LBRACKDORBRACKMINUSSTACK, XT_PLUS, XT_FETCH, XT_TO_IN, XT_STORE
    # else
    .word XT_DOBRANCH, 2f
1: 
    # [do]-pop drop [do]-pop drop [do]-pop drop
    .word XT_LBRACKDORBRACKMINUSPOP, XT_DROP, XT_LBRACKDORBRACKMINUSPOP, XT_DROP, XT_LBRACKDORBRACKMINUSPOP, XT_DROP
    # then
2:  # ;
    .word XT_EXIT
END LBRACKLOOPRBRACK

# ================================================================================
# :immed [+loop] ( step -- )
# ================================================================================
IMMED "[+loop]", LBRACKPLUSLOOPRBRACK /* ( n -- ) add n (positive only) to the index, repeat from after [do] while index < limit */
    # [do]-sp 3 - cells [do]-stack + dup @ rot + swap !
    .word XT_LBRACKDORBRACKMINUSSP, XT_DOLITERAL, 0x3, XT_MINUS, XT_CELLS, XT_LBRACKDORBRACKMINUSSTACK, XT_PLUS, XT_DUP, XT_FETCH, XT_ROT, XT_PLUS, XT_SWAP, XT_STORE
    # [do]-sp 3 - cells [do]-stack + @
    .word XT_LBRACKDORBRACKMINUSSP, XT_DOLITERAL, 0x3, XT_MINUS, XT_CELLS, XT_LBRACKDORBRACKMINUSSTACK, XT_PLUS, XT_FETCH
    # [do]-sp 2 - cells [do]-stack + @
    .word XT_LBRACKDORBRACKMINUSSP, XT_TWO, XT_MINUS, XT_CELLS, XT_LBRACKDORBRACKMINUSSTACK, XT_PLUS, XT_FETCH
    # < if
    .word XT_LESS, XT_DOCONDBRANCH, 1f
    # [do]-sp 1- cells [do]-stack + @ >in !
    .word XT_LBRACKDORBRACKMINUSSP, XT_1MINUS, XT_CELLS, XT_LBRACKDORBRACKMINUSSTACK, XT_PLUS, XT_FETCH, XT_TO_IN, XT_STORE
    # else
    .word XT_DOBRANCH, 2f
1: 
    # [do]-pop drop [do]-pop drop [do]-pop drop
    .word XT_LBRACKDORBRACKMINUSPOP, XT_DROP, XT_LBRACKDORBRACKMINUSPOP, XT_DROP, XT_LBRACKDORBRACKMINUSPOP, XT_DROP
    # then
2:  # ;
    .word XT_EXIT
END LBRACKPLUSLOOPRBRACK

# ================================================================================
# :immed [i] [do]-sp 3 - cells [do]-stack + @ ;
# ================================================================================
IMMED "[i]", LBRACKIRBRACK /* ( -- n ) index of the innermost [do] loop */
.word XT_LBRACKDORBRACKMINUSSP, XT_DOLITERAL, 0x3, XT_MINUS, XT_CELLS, XT_LBRACKDORBRACKMINUSSTACK, XT_PLUS, XT_FETCH, XT_EXIT
END LBRACKIRBRACK
# ================================================================================
# :immed [j] [do]-sp 6 - cells [do]-stack + @ ;
# ================================================================================
IMMED "[j]", LBRACKJRBRACK /* ( -- n ) index of the next outer [do] loop */
.word XT_LBRACKDORBRACKMINUSSP, XT_DOLITERAL, 0x6, XT_MINUS, XT_CELLS, XT_LBRACKDORBRACKMINUSSTACK, XT_PLUS, XT_FETCH, XT_EXIT
END LBRACKJRBRACK
