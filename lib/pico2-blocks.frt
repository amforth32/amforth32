\ pico2-blocks.frt: Forth blocks for the Pico 2 W, in the file blocks.fb (plan:
\ common/blocks.md). Needs the file system words of the core (fs.* tar.*).
\
\ blocks.fb is the first file of the file system, after a padding file
\ .pad, so its data starts on a flash page: block n is at
\   fs.start + flash.page + n * 1024
\ and each flash page holds four blocks and nothing else. It is still an
\ ordinary tar entry (fs.dir, fs.file?, tar -xf on the PC).
\
\ Blocks are used in RAM: two page buffers hold a flash page (four blocks)
\ each. blk.update marks the buffer of the last blk.block changed; a changed
\ page is written back (erase, program) when its buffer is needed for
\ another page, or by blk.save-buffers / blk.flush. Power lost between the
\ erase and the program loses that page's four blocks.
\
\ blk.load interprets a block one 64-character line at a time, as fs.include
\ does a file: \ skips to the end of the line, a paren comment ends at the
\ end of the line, a colon definition can run over lines. Block 0 cannot be loaded.
\ Line 0 of a block is its title (blk.index, blk.dir).
\
\ Every word is prefixed blk. for now: the standard word X is blk.X.
\
\ Make blocks.fb once, on an empty file system:
\   fs.format #256 blk.make

\ --- buffers and state ---

#1024 constant blk.size           \ bytes a block
flash.page blk.size / constant blk.per   \ blocks a flash page
0 value blk.n                     \ blocks in blocks.fb; 0: none found (blk.open)
flash.page 2 * buffer: blk.bufs   \ two page buffers (the cache)
2 cells buffer: blk.pgs           \ each buffer: the page it holds, -1 none
2 cells buffer: blk.dirt          \ each buffer: changed (blk.update)
2 cells buffer: blk.used          \ each buffer: blk.tick when last used
0 value blk.tick                  \ use counter
0 value blk.cur                   \ buffer of the last blk.block / blk.buffer
#64 constant blk.cols             \ characters a line; 16 lines a block
variable blk.blk                  \ block being loaded, 0: none (standard BLK)
variable blk.scr                  \ block last listed (standard SCR)
0 value blk.ln                    \ line being loaded, 0-15
0 value blk.depth                 \ loads nested now
6 constant blk.max                \ loads nested at most
0 value blk.told                  \ where an error happened has been shown
#128 buffer: blk.lb               \ blk.wrap: a continued comment line
blk.cols buffer: blk.tb           \ blk.head: a title line
0 value blk.ob                    \ blk.import: block being written
0 value blk.ol                    \ ... its next line
0 value blk.dry                   \ ... true: counting, nothing written
0 value blk.part                  \ ... part of the file in this block
0 value blk.fa                    \ ... the file name
0 value blk.fu
0 value blk.fl                    \ ... line of the file, for errors
0 value blk.brk                   \ blk.cut: where to break a long line, 0: nowhere
0 value blk.brkc                  \ ... the break is in a \ comment
0 value blk.st                    \ ... 0: in code, -1: in a \ comment
0 value blk.pc                    \ ... the word before parses the next (blk.parser?)
#40 buffer: blk.wb                \ ... a word between spaces
0 value blk.nw                    \ ... words so far, not counting a lone \
0 value blk.cl                    \ line editor: the current line of block blk.scr
0 value blk.chg                   \ ... the block has changed since blk.edit

\ --- where blocks.fb is ---

: blk.hdr ( -- h ) fs.start flash.page + tar.blk - ;  \ its tar header
: blk.data ( -- addr ) fs.start flash.page + ;          \ block 0 in flash
: blk.open ( -- )                 \ blk.n from the header, 0 if not blocks.fb
  0 to blk.n blk.hdr dup tar.header? 0= if drop exit then
  dup tar.name s" blocks.fb" compare if drop exit then
  tar.size dup flash.page mod if drop exit then
  blk.size / to blk.n ;

\ --- the cache ---

: blk.buf ( i -- addr ) flash.page * blk.bufs + ;     \ buffer i
: blk.at ( p -- addr ) flash.page * blk.data + ;      \ page p in flash
: blk.same? ( a1 a2 -- f )        \ a page at a1 the same as at a2? (exact)
  flash.page 0 do
    over i + @ over i + @ <> if 2drop false unloop exit then
  cell +loop 2drop true ;
: blk.empty-buffers ( -- )        \ forget both buffers; changes are lost
  2 0 do -1 i cells blk.pgs + ! 0 i cells blk.dirt + ! loop ;
: blk.write ( i -- )              \ buffer i back to flash, if changed
  dup cells blk.dirt + dup @ 0= if 2drop exit then 0 swap !
  dup blk.buf swap cells blk.pgs + @ blk.at     ( buf addr )
  2dup blk.same? if 2drop exit then             \ no erase if nothing differs
  dup flash.erase flash.page fs.program ;
: blk.save-buffers ( -- ) 2 0 do i blk.write loop ;   \ write the changed ones
: blk.flush ( -- ) blk.save-buffers blk.empty-buffers ;
: blk.in ( p -- i | -1 )          \ the buffer holding page p
  -1 2 0 do over i cells blk.pgs + @ = if drop i then loop nip ;
: blk.lru ( -- i ) blk.used @ blk.used cell+ @ u> 1 and ;   \ the older buffer
: blk.get ( p -- i )              \ page p into a buffer
  dup blk.in dup 0< 0= if nip exit then drop
  blk.lru dup blk.write
  2dup cells blk.pgs + !
  swap blk.at over blk.buf flash.page move ;
: blk.check ( u -- u )            \ u a block of blocks.fb?
  blk.n 0= abort" blk: no blocks.fb"
  dup blk.n u< 0= if #-35 throw then ;          \ -35: invalid block number
: blk.addr ( u -- addr i )        \ block u in RAM, and its buffer
  blk.check blk.per /mod blk.get                ( r i )
  blk.tick 1+ dup to blk.tick over cells blk.used + !
  tuck blk.buf swap blk.size * + swap ;
: blk.block ( u -- addr ) blk.addr to blk.cur ;  \ block u, in RAM
: blk.buffer ( u -- addr ) blk.block ;          \ the same: the page is read anyway
: blk.update ( -- ) -1 blk.cur cells blk.dirt + ! ;   \ the last block changed

\ --- loading ---

\ blk.source does not change blk.cur: blk.update in a block being loaded
\ still marks the block the code asked for
: blk.source ( -- addr u ) blk.blk @ blk.addr drop blk.ln blk.cols * + blk.cols ;
: blk.refill ( -- f )             \ the next line; false after line 15
  blk.ln 1+ dup #16 < if to blk.ln 0 >in ! true else drop false then ;
: blk.lines ( -- ) begin refill while interpret repeat ;
: blk.where ( -- ) ."  in block " blk.blk @ u. ." line " blk.ln u. ;
: blk.load ( i*x u -- j*x )       \ interpret block u
  dup 0= abort" blk: block 0 cannot be loaded"
  blk.check blk.depth blk.max < 0= abort" blk: loads nested too deep"
  ['] source defer@ >r ['] refill defer@ >r >in @ >r
  blk.blk @ >r blk.ln >r
  blk.blk ! -1 to blk.ln
  blk.depth 0= if 0 to blk.told then
  ['] blk.source is source ['] blk.refill is refill
  blk.depth 1+ to blk.depth ['] blk.lines catch blk.depth 1- to blk.depth
  dup if blk.told 0= if blk.where true to blk.told then then
  r> to blk.ln r> blk.blk ! r> >in ! r> is refill r> is source
  throw ;
: blk.thru ( i*x u1 u2 -- j*x ) 1+ swap ?do i blk.load loop ;   \ u1 to u2
: blk.+load ( n -- ) blk.blk @ + blk.load ;   \ relative to the block being loaded
: blk.+thru ( n1 n2 -- ) blk.blk @ tuck + >r + r> blk.thru ;
: blk.loading ( -- ) blk.blk @ 0= abort" blk: not loading a block" ;
: blk.--> ( -- )                  \ go on with the next block
  blk.loading blk.blk @ 1+ blk.check blk.blk ! -1 to blk.ln source nip >in ! ;
immediate
: blk.\s ( -- ) blk.loading #15 to blk.ln source nip >in ! ;  \ skip the rest
immediate

\ --- looking at blocks ---

: blk.peek ( u -- addr )          \ block u to read: in its buffer if there, else flash
  blk.check blk.per /mod dup blk.in dup 0< if drop blk.at else nip blk.buf then
  swap blk.size * + ;
: blk.-trailing ( c-addr u -- c-addr u' )
  begin dup if 2dup + 1- c@ bl = else false then while 1- repeat ;
: blk.ltype ( addr -- ) blk.cols blk.-trailing type ;   \ a line, no trailing spaces
: blk.list ( u -- )               \ the 16 lines of block u
  dup blk.scr ! cr ." block " dup u. blk.peek
  #16 0 do cr i 2 u.r ."  |" dup i blk.cols * + blk.cols type ." |" loop drop ;
: blk.blank? ( addr -- f )        \ a block of spaces only?
  true swap blk.size 0 do
    dup i + @ $20202020 <> if nip false swap leave then
  cell +loop drop ;
: blk.title ( u -- ) dup 3 u.r space blk.peek blk.ltype ;   \ number and line 0
: blk.index ( u1 u2 -- ) 1+ swap ?do cr i blk.title loop ;  \ titles of u1 to u2
: blk.dir ( -- )                  \ titles of the blocks that are not blank
  0 blk.n 0 ?do i blk.peek blk.blank? if 1+ else cr i blk.title then loop
  cr . ." blank blocks" ;
: blk.free ( n -- u )             \ first of n blank blocks in a row, from 1; -1 none
  0 blk.n 1 ?do
    i blk.peek blk.blank? if 1+ else drop 0 then
    2dup = if nip i swap - 1+ unloop exit then
  loop 2drop -1 ;
: blk.at? ( c-addr u blk ln -- f ) \ text in line ln of block blk?
  swap blk.peek swap blk.cols * + blk.cols 2swap search nip nip ;
: blk.rest ( "text" -- c-addr u ) \ the rest of the input line
  0 parse 0 max ;                  \ parse gives -1 when nothing follows
: blk.find ( "text" -- )          \ the blocks and lines holding text
  blk.rest begin dup if over c@ bl = else false then while 1 /string repeat
  dup 0= if 2drop exit then
  blk.n 0 ?do
    #16 0 do
      2dup j i blk.at? if
        cr j 3 u.r i 3 u.r space j blk.peek i blk.cols * + blk.ltype
      then
    loop
  loop 2drop ;

\ --- time stamp ---

defer blk.time ( -- u )           \ seconds since 1970-01-01 UTC; 0 for now
: blk.0 ( -- u ) 0 ;
' blk.0 is blk.time
: blk.ymd ( u -- y m d )          \ seconds since 1970-01-01 to a date (UTC)
  0 #86400 um/mod nip #719468 +                 ( z )
  dup #146097 / dup >r #146097 * -              ( doe )
  dup dup #1460 / - over #36524 / + over #146096 / - #365 /   ( doe yoe )
  dup r> #400 * + >r                            ( doe yoe )
  dup #365 * over 4 / + swap #100 / - -         ( doy )
  dup 5 * 2 + #153 /                            ( doy mp )
  tuck #153 * 2 + 5 / - 1+                      ( mp d )
  swap dup #10 < if 3 + else 9 - then           ( d m )
  r> over 3 < if 1+ then rot >r swap r> ;
: blk.date ( u addr -- )          \ the date of u as yyyy-mm-dd, at addr
  >r blk.ymd swap #100 * + swap #10000 * + 0
  <# # # [char] - hold # # [char] - hold # # # # #> r> swap move ;
: blk.title? ( addr -- f )        \ line 0 at addr starts, after spaces, with \
  blk.cols 0 do dup i + c@ bl <> if i + c@ [char] \ = unloop exit then loop drop false ;
: blk.stamp ( u -- )              \ today's date at the end of line 0 of block u,
  blk.block dup blk.title? 0= if drop exit then   \ if line 0 is a title: else code
  blk.time swap blk.cols + #10 - blk.date blk.update ;

\ --- importing a file ---

\ Each block: line 0 the file name, the part number and the date; lines
\ 1-14 the file; line 15 blk.--> if the file goes on. A line over 64
\ characters is broken before a word at or before column 64, not in a
\ string, a paren comment or after a word that parses the next one (: constant
\ to ' [char] ...: blocks are loaded a line at a time). A broken \ comment
\ goes on with \ on the next line. A comment that cannot be broken (a
\ ruler of dashes) is cut at 64; code that cannot be broken is an error.

: blk.scan ( c-addr u i c -- c-addr u i' )   \ the first c at or after i, else u
  >r begin 2dup > if 2 pick over + c@ r@ <> else false then while 1+ repeat
  r> drop ;
: blk.skip ( c-addr u i -- c-addr u i' )     \ past spaces
  begin 2dup > if 2 pick over + c@ bl = else false then while 1+ repeat ;
: blk.is ( c-addr u ws we c-addr2 u2 -- c-addr u ws we f )   \ the word is it?
  2>r 3 pick 2 pick + over 3 pick - 2r> compare 0= ;
: blk.p1 ( -- c-addr u )          \ words that parse the next one
  s"  : to is ' ['] postpone char [char] create defer marker see " ;
: blk.p2 ( -- c-addr u )
  s"  constant variable 2constant 2variable value 2value nvariable pvalue fs.include " ;
: blk.parser? ( c-addr u -- f )   \ does the word parse the next one? (a name, a char)
  dup #30 > if 2drop false exit then
  2dup + 1- c@ [char] : = if 2drop true exit then     \ : buffer: cond: ...
  bl blk.wb c! tuck blk.wb 1+ swap move bl over blk.wb + 1+ c!
  blk.wb swap 2 + 2dup blk.p1 2swap search nip nip >r blk.p2 2swap search nip nip r> or ;
: blk.cw ( c-addr u ws we -- c-addr u i )    \ past a word of code
  blk.pc if 0 to blk.pc nip exit then
  s" \" blk.is if -1 to blk.st nip exit then
  s" (" blk.is >r s" .(" blk.is r> or if nip [char] ) blk.scan 1+ exit then
  3 pick 2 pick + over 3 pick - blk.parser? to blk.pc
  3 pick over + 1- c@ [char] " = if nip 1+ [char] " blk.scan 1+ exit then
  nip ;
: blk.cut ( c-addr u -- c-addr u ) \ blk.brk blk.brkc: where to break the line
  0 to blk.brk 0 to blk.st 0 to blk.pc 0 to blk.nw 0
  begin blk.skip 2dup > over blk.cols 1+ < and while
    blk.nw blk.pc 0= and if dup to blk.brk blk.st to blk.brkc then
    dup >r bl blk.scan r> swap
    s" \" blk.is 0= if blk.nw 1+ to blk.nw then
    blk.st if nip else blk.cw then
  repeat drop ;
: blk.wl ( c-addr u ln -- )       \ line ln of block blk.ob, unless counting
  blk.dry if drop 2drop exit then
  blk.cols * blk.ob blk.block + dup blk.cols bl fill swap move blk.update ;
: blk.head ( -- )                 \ line 0 of block blk.ob; counting: is it blank?
  blk.dry if
    blk.ob blk.peek blk.blank? if exit then
    cr ." block " blk.ob u. true abort" blk: not blank"
  then
  blk.tb blk.cols bl fill s" \ " blk.tb swap move
  blk.fa blk.tb 2 + blk.fu move
  blk.part 0 <# #s #> blk.tb 3 + blk.fu + swap move
  blk.time blk.tb blk.cols + #10 - blk.date
  blk.tb blk.cols 0 blk.wl ;
: blk.newblk ( -- ) blk.part 1+ to blk.part blk.head 1 to blk.ol ;
: blk.out ( c-addr u -- )         \ the next line of the file into the blocks
  blk.ol #15 = if s" blk.-->" #15 blk.wl blk.ob 1+ to blk.ob blk.newblk then
  blk.ol blk.wl blk.ol 1+ to blk.ol ;
: blk.wrap ( c-addr u -- )        \ a line of the file, broken into lines of 64
  begin dup blk.cols > while
    blk.cut blk.brk 0= if
      blk.st if drop blk.cols blk.out exit then     \ a comment: cut at 64
      cr ." file line " blk.fl u. true abort" blk: cannot break this line" then
    over blk.brk blk.-trailing blk.out
    blk.brk /string
    blk.brkc if
      dup #120 > abort" blk: line too long"
      tuck blk.lb 2 + swap move s" \ " blk.lb swap move blk.lb swap 2 +
    then
  repeat blk.out ;
: blk.pass ( addr len -- )        \ all lines of the file
  0 to blk.part 0 to blk.fl blk.newblk
  begin dup while
    2dup #10 cscan dup >r
    dup if 2dup + 1- c@ #13 = if 1- then then
    blk.fl 1+ to blk.fl blk.wrap
    r> 1+ over min /string
  repeat 2drop ;
: blk.import ( c-addr u first -- next ) \ file c-addr u into blocks from first on
  >r 2dup fs.file? 0= if 2drop r> drop #-38 throw then
  2swap #40 min to blk.fu to blk.fa
  true to blk.dry r@ to blk.ob 2dup blk.pass
  false to blk.dry r> to blk.ob blk.pass
  blk.save-buffers blk.ob 1+ ;

\ --- line editor ---

\ The block being edited is blk.scr, with a current line. Each command is
\ one input line; text runs to the end of it (cut at 64). blk.done (or
\ blk.edit of another block) stamps a changed block, unless it is blank.

: blk.la ( n -- addr ) blk.cols * blk.scr @ blk.block + ;   \ line n, in RAM
: blk.lt ( n -- ) cr dup 2 u.r ."  |" blk.la blk.cols type ." |" ;   \ show line n
: blk.set ( c-addr u n -- )       \ line n of the block is the text
  blk.la dup blk.cols bl fill swap move blk.update true to blk.chg ;
: blk.text ( "text" -- c-addr u ) \ the rest of the input line, at most 64
  blk.rest dup blk.cols > if ."  (cut at 64)" blk.cols min then ;
: blk.end ( -- )                  \ stamp the block if it changed and is not blank
  blk.chg if blk.scr @ dup blk.peek blk.blank? if drop else blk.stamp then then
  0 to blk.chg ;
: blk.l ( -- ) blk.scr @ blk.list ;                  \ list the block again
: blk.edit ( u -- ) blk.end blk.check blk.scr ! 0 to blk.cl blk.l ;
: blk.t ( n -- ) dup #16 u< 0= if #-24 throw then dup to blk.cl blk.lt ;
: blk.p ( "text" -- ) blk.text blk.cl blk.set blk.cl blk.lt ;   \ put
: blk.u ( "text" -- )             \ insert under the current line; line 15 is lost
  blk.text blk.cl #15 < 0= abort" blk: no line under line 15"
  blk.cl 1+ blk.la dup blk.cols + #14 blk.cl - blk.cols * move   \ lines down
  blk.cl 1+
  dup to blk.cl blk.set blk.cl blk.lt ;
: blk.x ( -- )                    \ delete the current line; line 15 becomes blank
  blk.cl dup 1+ blk.la swap blk.la #15 blk.cl - blk.cols * move
  s" " #15 blk.set blk.cl blk.lt ;
: blk.f ( "text" -- )             \ the next line holding text becomes the current one
  blk.rest dup 0= if 2drop exit then
  #16 1 do
    2dup blk.scr @ blk.cl i + #15 and blk.at? if
      2drop blk.cl i + #15 and blk.t unloop exit
    then
  loop 2drop ."  not found" ;
: blk.wipe ( -- ) blk.scr @ blk.block blk.size bl fill blk.update true to blk.chg ;
: blk.copy ( from to -- )         \ block from into block to, stamped
  swap blk.block swap dup >r blk.block blk.size move blk.update r> blk.stamp ;
: blk.done ( -- ) blk.end blk.flush ;                \ stamp, write back

\ --- making blocks.fb ---

: blk.put ( len -- )              \ len bytes of spaces into the open tar entry
  begin dup while
    dup flash.page min
    blk.bufs tar.sdst @ 2 pick fs.program
    dup tar.sdst +! dup negate tar.sleft +! -
  repeat drop ;
: blk.make ( n -- )               \ .pad and a blank blocks.fb of n blocks
  dup 0= over blk.size * flash.page mod or abort" blk: n not a whole number of pages"
  tar.end fs.start <> abort" blk: the file system is not empty"
  blk.empty-buffers blk.bufs flash.page bl fill
  flash.page 2 tar.blk * - dup s" .pad" tar.open blk.put tar.close
  blk.size * dup s" blocks.fb" tar.open blk.put tar.close blk.open ;

blk.empty-buffers
blk.open
