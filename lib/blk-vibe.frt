\ blk-vibe.frt: a full-screen block editor for a VT100 terminal (picocom,
\ screen, Emacs term), after VIBE (Sam Falvo) and the RETRO block editor.
\ Needs pico2-blocks.frt. amforth-shell is line based: it will not do.
\
\   #252 blk.vi        edit block 252
\
\ Two modes. Command mode (the start): each key runs its handler, the word
\ blk.k.<key>, found by name: a new command is a new word. Names ignore
\ case, so an upper case key's handler is blk.k.+<key> (O: blk.k.+o).
\   h j k l, arrows  move          0 $   start / end of the line
\   i  insert here    a  insert after    r<c>  replace a character
\   x  delete a character               o O   open a line below / above
\   D  delete the line                  [ ]   previous / next block
\   Z  save (stamp, blk.flush)          q     save and quit
\ Insert mode: characters go in at the cursor (the line's last one falls
\ off), backspace deletes, return goes to the next line, ESC back to
\ command mode. A changed block is stamped when it is left or saved.

\ --- state ---

0 value blk.cc                    \ the cursor column, 0-63 (the line: blk.cl)
0 value blk.ins                   \ insert mode?
0 value blk.quit                  \ leave the editor
#16 buffer: blk.kn                \ the name of a key's handler

\ --- terminal ---

: blk.csi ( -- ) #27 emit [char] [ emit ;
: blk.xy ( col row -- ) blk.csi 0 u.r [char] ; emit 0 u.r [char] H emit ;
: blk.row ( n -- )                \ draw line n of the block
  1 over 3 + blk.xy dup 2 u.r [char] | emit
  blk.la blk.cols type [char] | emit ;
: blk.frame ( row -- )            \ a line of dashes above or below the block
  3 swap blk.xy [char] + emit blk.cols 0 do [char] - emit loop [char] + emit ;
: blk.status ( -- )               \ row 1: block, title, line, column, mode
  1 1 blk.xy blk.csi [char] K emit
  ." block " blk.scr @ 0 u.r ."   line " blk.cl 0 u.r ."  col " blk.cc 0 u.r
  blk.ins if ."   INSERT" else ."   command" then blk.chg if ."   changed" then ;
: blk.cursor ( -- ) blk.cc 4 + blk.cl 3 + blk.xy ;
: blk.page ( -- )                 \ the whole screen
  blk.csi ." 2J" 2 blk.frame #16 0 do i blk.row loop #19 blk.frame
  1 #20 blk.xy ." hjkl 0 $ move  i a insert  x r D o O edit  [ ] block  Z save  q quit"
  blk.status blk.cursor ;

\ --- editing ---

: blk.touch ( -- ) blk.update true to blk.chg ;
: blk.here ( -- addr ) blk.cl blk.la blk.cc + ;   \ the cursor's character
: blk.left ( -- n ) blk.cols blk.cc - 1- ;         \ characters right of the cursor
: blk.open ( n -- )               \ a blank line at n; the lines below move down
  dup >r blk.la dup blk.cols + #15 r@ - blk.cols * move s" " r> blk.set ;
: blk.kill ( n -- )               \ delete line n; the lines below move up
  dup >r 1+ blk.la r@ blk.la #15 r> - blk.cols * move s" " #15 blk.set ;
: blk.delc ( -- )                 \ delete the character at the cursor
  blk.here dup 1+ swap blk.left move bl blk.cl blk.la blk.cols + 1- c! blk.touch ;
: blk.insc ( c -- )               \ insert c at the cursor; the last falls off
  blk.here dup 1+ blk.left move blk.here c! blk.touch
  blk.cc 1+ blk.cols 1- min to blk.cc ;
: blk.goto ( u -- )               \ another block
  dup blk.n u< 0= if drop exit then
  blk.end blk.scr ! 0 to blk.cl 0 to blk.cc blk.page ;

\ --- command keys: blk.k.<key> ---

: blk.k.h ( -- ) blk.cc 1- 0 max to blk.cc ;
: blk.k.l ( -- ) blk.cc 1+ blk.cols 1- min to blk.cc ;
: blk.k.k ( -- ) blk.cl 1- 0 max to blk.cl ;
: blk.k.j ( -- ) blk.cl 1+ #15 min to blk.cl ;
: blk.k.0 ( -- ) 0 to blk.cc ;
: blk.k.$ ( -- )                  \ after the last character of the line
  blk.cl blk.la blk.cols blk.-trailing nip blk.cols 1- min to blk.cc ;
: blk.k.i ( -- ) true to blk.ins ;
: blk.k.a ( -- ) blk.k.l true to blk.ins ;
: blk.k.x ( -- ) blk.delc blk.cl blk.row ;
: blk.k.r ( -- ) key dup bl < if drop exit then blk.here c! blk.touch blk.cl blk.row ;
: blk.k.o ( -- )
  blk.cl #15 < 0= if exit then
  blk.cl 1+ dup blk.open to blk.cl 0 to blk.cc true to blk.ins blk.page ;
: blk.k.+o ( -- ) blk.cl blk.open 0 to blk.cc true to blk.ins blk.page ;
: blk.k.+d ( -- ) blk.cl blk.kill blk.page ;
: blk.k.[ ( -- ) blk.scr @ 1- blk.goto ;
: blk.k.] ( -- ) blk.scr @ 1+ blk.goto ;
: blk.k.+z ( -- ) blk.end blk.flush ;
: blk.k.q ( -- ) blk.k.+z true to blk.quit ;

\ --- keys ---

: blk.handler ( c -- xt | 0 )     \ blk.k.<c>; blk.k.+<c> for an upper case letter
  s" blk.k." blk.kn swap move
  dup [char] A [char] Z 1+ within if
    [char] + blk.kn 6 + c! bl or blk.kn 7 + c! blk.kn 8
  else blk.kn 6 + c! blk.kn 7 then
  find-xt 0= if 0 then ;
: blk.cmd ( c -- ) blk.handler ?dup if execute else 7 emit then ;   \ unknown: bell
: blk.esc ( -- c | 0 )            \ after ESC: an arrow as h j k l, else 0 (ESC alone)
  #20 ms key? 0= if 0 exit then key [char] [ <> if 0 exit then
  key case
    [char] A of [char] k endof  [char] B of [char] j endof
    [char] C of [char] l endof  [char] D of [char] h endof
    0 swap
  endcase ;
: blk.ikey ( c -- )               \ insert mode
  dup #13 = over #10 = or if drop blk.k.j 0 to blk.cc exit then
  dup 8 = over #127 = or if drop blk.cc if blk.k.h blk.delc then blk.cl blk.row exit then
  dup bl #127 within if blk.insc blk.cl blk.row exit then
  drop 7 emit ;
: blk.key ( c -- )
  dup #27 = if drop blk.esc ?dup if blk.cmd else false to blk.ins then exit then
  blk.ins if blk.ikey else blk.cmd then ;

: blk.vi ( u -- )                 \ edit block u full screen; q to leave
  blk.end blk.check blk.scr ! 0 to blk.cl 0 to blk.cc
  false to blk.ins false to blk.quit blk.page
  begin key blk.key blk.quit 0= while blk.status blk.cursor repeat
  blk.csi ." 2J" 1 1 blk.xy ;
