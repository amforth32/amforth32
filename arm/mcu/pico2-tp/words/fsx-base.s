# transpiling lib/fsx-base.frt on 2026/12/19 21:04:26

# fsx-base.frt: step 1 of 3 (fsx-base, fsx-fat, fsx): the fs helpers, which
# use no format hook. From lib/fs.frt (its "generic words" up to fs.wh?),
# unchanged. Load order: fsx-base.frt, fsx-fat.frt, fsx.frt.

# ---------------------------------------------------------------------
# generic words

# ================================================================================
# : fs.erased ( -- c ) flash.erased $ff and ;
# ================================================================================
COLON "fs.erased", FSDOTERASED /* ( -- c ) */
/*
   value of an erased byte in the area
*/
.word XT_FLASH_ERASED, XT_DOLITERAL, 0xFF, XT_AND, XT_EXIT
END FSDOTERASED

# ================================================================================
# : fs.cell@ ( addr n -- x )
# ================================================================================
COLON "fs.cell@", FSDOTCELLAT /* ( addr n -- x ) */
/*
   n (1..cell) bytes from addr as a little-endian cell, the rest 0
*/
    # 0 swap 0 ?do over i + c@ i #8 * lshift or loop nip ;
    .word XT_ZERO, XT_SWAP, XT_ZERO, XT_QDOCHECK, XT_DOCONDBRANCH, 1f, XT_DODO
2:  .word XT_OVER, XT_I, XT_PLUS, XT_CFETCH, XT_I, XT_DOLITERAL, 0x8, XT_STAR, XT_LSHIFT, XT_OR, XT_DOLOOP, 2b
1:  .word XT_NIP, XT_EXIT
END FSDOTCELLAT

# ================================================================================
# : fs.program ( src dst len -- )
# ================================================================================
COLON "fs.program", FSDOTPROGRAM /* ( src dst len -- ) */
/*
   write len bytes from src to the area at dst (cell aligned, erased)
   with !i; a partial last cell is padded with zero bytes
*/
    # dup 0 ?do
    .word XT_DUP, XT_ZERO, XT_QDOCHECK, XT_DOCONDBRANCH, 1f, XT_DODO
2:
      # 2 pick i +  over i - cell min  fs.cell@
      .word XT_TWO, XT_PICK, XT_I, XT_PLUS, XT_OVER, XT_I, XT_MINUS, XT_CELL, XT_MIN, XT_FSDOTCELLAT
      # 2 pick i + !i
      .word XT_TWO, XT_PICK, XT_I, XT_PLUS, XT_STORE_I
    # cell +loop
    .word XT_CELL, XT_DOPLUSLOOP, 2b
1:
    # drop 2drop ;
    .word XT_DROP, XT_2DROP, XT_EXIT
END FSDOTPROGRAM

# ================================================================================
# : fs.bsum ( addr u -- n ) 0 -rot bounds ?do i c@ + loop ;
# ================================================================================
COLON "fs.bsum", FSDOTBSUM /* ( addr u -- n ) */
/*
   byte sum of addr u (#fsappend checks a file with it)
*/
.word XT_ZERO, XT_MROT, XT_BOUNDS, XT_QDOCHECK, XT_DOCONDBRANCH, 1f, XT_DODO
2: .word XT_I, XT_CFETCH, XT_PLUS, XT_DOLOOP, 2b
1: .word XT_EXIT
END FSDOTBSUM

# ================================================================================
# : fs.wh ( -- c-addr u ) s" .wh." ;
# ================================================================================
COLON "fs.wh", FSDOTWH /* ( -- c-addr u ) */
STRING ".wh."
.word XT_EXIT
END FSDOTWH

# ================================================================================
# : fs.wh? ( c-addr u e-addr eu -- f )
# ================================================================================
COLON "fs.wh?", FSDOTWHQ /* ( c-addr u e-addr eu -- f ) */
/*
   entry name e-addr eu is the whiteout of name c-addr u
*/
    # dup 4 < if 2drop 2drop false exit then
    .word XT_DUP, XT_FOUR, XT_LESS, XT_DOCONDBRANCH, 1f, XT_2DROP, XT_2DROP, XT_FALSE, XT_FINISH
1:
    # over 4 fs.wh compare if 2drop 2drop false exit then
    .word XT_OVER, XT_FOUR, XT_FSDOTWH, XT_COMPARE, XT_DOCONDBRANCH, 2f, XT_2DROP, XT_2DROP, XT_FALSE, XT_FINISH
2:
    # 4 /string compare 0= ;
    .word XT_FOUR, XT_SLASHSTRING, XT_COMPARE, XT_ZEROEQUAL, XT_EXIT
END FSDOTWHQ
