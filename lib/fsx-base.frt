\ fsx-base.frt: step 1 of 3 (fsx-base, fsx-fat, fsx): the fs helpers, which
\ use no format hook. From lib/fs.frt (its "generic words" up to fs.wh?),
\ unchanged. Load order: fsx-base.frt, fsx-fat.frt, fsx.frt.

\ ---------------------------------------------------------------------
\ generic words

\ value of an erased byte in the area
: fs.erased ( -- c ) flash.erased $ff and ;

\ n (1..cell) bytes from addr as a little-endian cell, the rest 0
: fs.cell@ ( addr n -- x )
   0 swap 0 ?do over i + c@ i #8 * lshift or loop nip ;

\ write len bytes from src to the area at dst (cell aligned, erased)
\ with !i; a partial last cell is padded with zero bytes
: fs.program ( src dst len -- )
   dup 0 ?do
      2 pick i +  over i - cell min  fs.cell@
      2 pick i + !i
   cell +loop
   drop 2drop ;

\ byte sum of addr u (#fsappend checks a file with it)
: fs.bsum ( addr u -- n ) 0 -rot bounds ?do i c@ + loop ;

: fs.wh ( -- c-addr u ) s" .wh." ;

\ entry name e-addr eu is the whiteout of name c-addr u
: fs.wh? ( c-addr u e-addr eu -- f )
   dup 4 < if 2drop 2drop false exit then
   over 4 fs.wh compare if 2drop 2drop false exit then
   4 /string compare 0= ;
