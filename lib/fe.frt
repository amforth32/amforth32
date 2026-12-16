\ fe.frt: a small full-screen editor for files in the file system, for a
\ VT100 terminal (minicom, picocom) over USB or the UART. amforth-shell is
\ line based: it will not do. Plan and key codes: common/fat.md, F6.
\
\   fs.include fe.frt
\   edit name          edit the file, or start a new one
\
\ No modes: a printable key goes in at the cursor. C- is control, M- is
\ ESC, then the key.
\   arrows, C-f C-b C-n C-p     move          C-a C-e   start / end of line
\   C-z C-v PgDn                page down     C-q M-v PgUp    page up
\   C-x C-a, C-x < or M-<       file start    C-x C-e, C-x > or M->   file end
\   Backspace (C-h), DEL $7F    delete back   C-d Delete      delete here
\   Return  new line            C-x o C-o     open a line
\   C-k  kill to the end of the line, or the line end itself; more C-k in
\        a row add to the same kill        C-y  put the last kill back
\   C-s  search as you type, case ignored: C-s next (after "not found"
\        from the top), Backspace shorter, C-g back, Return or any other
\        key ends it; C-s C-s the last search again
\   C-x C-s save                C-x w         save under another name
\   C-x C-f open another file   C-x C-c quit  C-l redraw
\ A question in the status line: Return answers it, C-g cancels. The code
\ of a key that does nothing is shown there (fe.key).
\
\ The text is in one buffer of fe.size bytes with a gap at the cursor:
\ fe.b .. fe.g is the text before the cursor, fe.e .. fe.z the text from
\ it on. It and the kill buffer (fe.ksize) are in the free RAM above the
\ RAM dictionary while edit runs; nothing is compiled meanwhile, and
\ nothing is held afterwards.
\ A tab shows as one blank, any other control or non-ASCII byte as a dot;
\ the bytes themselves are kept. Saving goes through fs.add.

\ --- state ---

#65536 constant fe.size           \ the text buffer, bytes
#8192 constant fe.ksize           \ the kill buffer
#80 value fe.w                    \ the terminal: columns
#24 value fe.h                    \ and rows, the last one for the status
variable fe.b                     \ buffer start
variable fe.g                     \ gap start: the cursor
variable fe.e                     \ gap end: the character at the cursor
variable fe.z                     \ buffer end
variable fe.ln                    \ the cursor's line, from 0
variable fe.tl                    \ the top line on the screen
variable fe.lf                    \ the leftmost column on the screen
variable fe.goal                  \ the column up and down aim for
variable fe.vert                  \ the last key moved up or down
variable fe.chg                   \ changed since the last save
variable fe.done                  \ leave the editor
variable fe.rd                    \ to redraw: 0 nothing, 1 the line, 2 all
variable fe.ma                    \ message in the status line: address
variable fe.mu                    \ and length
#256 buffer: fe.nm                \ the file name
variable fe.nu                    \ and its length
#256 buffer: fe.in                \ the answer to a question
variable fe.bad                   \ a key that does nothing, or 0
variable fe.kb                    \ the kill buffer
variable fe.kn                    \ and the length of the kill in it
variable fe.kl                    \ this key killed
variable fe.kc                    \ the key before it killed
#64 buffer: fe.pt                 \ the search pattern
variable fe.pn                    \ and its length
variable fe.po                    \ the length of the last one
variable fe.so                    \ where the search began
variable fe.nf                    \ not found
variable fe.sr                    \ searching

: fe.say ( c-addr u -- ) fe.mu ! fe.ma ! ;
: fe.all ( -- ) 2 fe.rd ! ;
: fe.touch ( -- ) true fe.chg ! fe.rd @ 1 max fe.rd ! ;

\ --- the text ---

: fe.len ( -- n ) fe.g @ fe.b @ - fe.z @ fe.e @ - + ;
: fe.prev ( -- c )                \ the character before the cursor; LF at the start
  fe.g @ dup fe.b @ = if drop #10 else 1- c@ then ;
: fe.next ( -- c )                \ the character at the cursor; LF at the end
  fe.e @ dup fe.z @ = if drop #10 else c@ then ;
: fe.fwd ( -- f )                 \ one character right; false at the end
  fe.e @ fe.z @ = if false exit then
  fe.e @ c@ dup fe.g @ c! 1 fe.e +! 1 fe.g +!
  #10 = if 1 fe.ln +! then true ;
: fe.bwd ( -- f )                 \ one character left; false at the start
  fe.g @ fe.b @ = if false exit then
  -1 fe.g +! -1 fe.e +! fe.g @ c@ dup fe.e @ c!
  #10 = if -1 fe.ln +! then true ;
: fe.ins ( c -- )                 \ insert c before the cursor
  fe.g @ fe.e @ = if drop s" buffer full" fe.say exit then
  dup fe.g @ c! 1 fe.g +! fe.touch
  #10 = if 1 fe.ln +! fe.all then ;
: fe.col ( -- n )                 \ the cursor's column, from 0
  fe.g @ begin dup fe.b @ u> while
    dup 1- c@ #10 = if fe.g @ swap - exit then 1-
  repeat fe.g @ swap - ;

\ --- screen ---

: fe.csi ( -- ) #27 emit [char] [ emit ;
: fe.xy ( col row -- )            \ cursor to col, row, from 0
  fe.csi 1+ 0 u.r [char] ; emit 1+ 0 u.r [char] H emit ;
: fe.clr ( -- ) fe.csi [char] K emit ;
: fe.rows ( -- n ) fe.h 1- ;      \ rows of text
: fe.show ( c -- )
  dup #9 = if drop bl then
  dup bl $7F within 0= if drop [char] . then emit ;
: fe.norm ( a -- a' )             \ over the gap
  dup fe.g @ = if drop fe.e @ then ;
: fe.line ( a -- a' | 0 )         \ draw the line at a; the next line, 0: none
  0 begin
    over fe.z @ = if 2drop fe.clr 0 exit then
    over c@ dup #10 <> while
    over fe.lf @ dup fe.w + 1- within if fe.show else drop then
    1+ swap 1+ fe.norm swap
  repeat 2drop fe.clr 1+ fe.norm ;
: fe.up@ ( n -- a )               \ start of the line n lines above the cursor's
  fe.g @ begin dup fe.b @ u> while
    dup 1- c@ #10 = if
      over 0= if nip fe.norm exit then swap 1- swap
    then 1-
  repeat nip fe.norm ;
: fe.row ( -- n ) fe.ln @ fe.tl @ - ;
: fe.text ( -- )                  \ all rows of text
  fe.row fe.up@ fe.rows 0 do
    0 i fe.xy dup if fe.line else fe.clr then
  loop drop ;
: fe.status ( -- )
  0 fe.rows fe.xy fe.csi ." 7m"
  fe.nm fe.nu @ #30 min type fe.chg @ if ."  *" then
  ."   line " fe.ln @ 1+ 0 u.r ."  col " fe.col 1+ 0 u.r
  ."   " fe.len 0 u.r ."  bytes"
  fe.bad @ if ."   no key $" base @ hex fe.bad @ 0 u.r base ! then
  fe.sr @ if ."   search: " fe.pt fe.pn @ type then
  fe.mu @ if ."   " fe.ma @ fe.mu @ type then
  fe.clr fe.csi ." 0m" ;
: fe.scroll ( -- )                \ keep the cursor on the screen
  fe.row dup 0< swap fe.rows < 0= or if
    fe.ln @ fe.rows 2/ - 0 max fe.tl ! fe.all
  then
  fe.col dup fe.lf @ dup fe.w + 1- within if drop exit then
  dup fe.w 1- < if drop 0 else fe.w 2/ - then fe.lf ! fe.all ;
: fe.draw ( -- )
  fe.scroll
  fe.rd @ 2 = if fe.text then
  fe.rd @ 1 = if 0 fe.row fe.xy 0 fe.up@ fe.line drop then
  0 fe.rd ! fe.status
  fe.col fe.lf @ - fe.row fe.xy ;

\ --- what the keys do ---

: fe.right ( -- ) fe.fwd drop ;
: fe.left ( -- ) fe.bwd drop ;
: fe.bol ( -- ) begin fe.prev #10 <> while fe.left repeat ;
: fe.eol ( -- ) begin fe.next #10 <> while fe.right repeat ;
: fe.aim ( -- )                   \ from the line start to the goal column
  true fe.vert !
  fe.goal @ 0 ?do fe.next #10 = if leave then fe.right loop ;
: fe.down ( -- ) fe.eol fe.right fe.bol fe.aim ;
: fe.up ( -- ) fe.bol fe.left fe.bol fe.aim ;
: fe.pgdn ( -- )
  fe.rows 2 - dup 0 do fe.down loop
  fe.tl @ + fe.ln @ min fe.tl ! fe.all ;
: fe.pgup ( -- )
  fe.rows 2 - dup 0 do fe.up loop
  fe.tl @ swap - 0 max fe.tl ! fe.all ;
: fe.home ( -- ) begin fe.bwd 0= until ;
: fe.end ( -- ) begin fe.fwd 0= until ;
: fe.del ( -- )                   \ delete the character at the cursor
  fe.e @ fe.z @ = if exit then
  fe.next 1 fe.e +! fe.touch #10 = if fe.all then ;
: fe.bs ( -- )                    \ delete the character before the cursor
  fe.bwd if fe.del then ;
: fe.cr ( -- ) #10 fe.ins ;
: fe.open ( -- ) fe.cr fe.left ;
: fe.rest ( -- n )                \ characters from the cursor to the line end
  fe.e @ begin
    dup fe.z @ = if fe.e @ - exit then dup c@ #10 <>
  while 1+ repeat fe.e @ - ;
: fe.kill ( -- )
  fe.e @ fe.z @ = if exit then
  fe.kc @ 0= if 0 fe.kn ! then
  fe.rest 1 max                   \ at the line end: the LF
  dup fe.kn @ + fe.ksize u> if
    drop true fe.kl ! s" kill buffer full" fe.say exit
  then
  fe.next #10 = if fe.all then
  fe.e @ fe.kb @ fe.kn @ + 2 pick move
  dup fe.kn +! fe.e +! fe.touch true fe.kl ! ;
: fe.yank ( -- )
  fe.kn @ fe.e @ fe.g @ - u> if s" buffer full" fe.say exit then
  fe.kn @ 0 ?do fe.kb @ i + c@ fe.ins loop ;
: fe.redraw ( -- ) fe.csi ." 2J" fe.all ;
: fe.tail ( -- n ) fe.z @ fe.e @ - ;
: fe.write ( c-addr u -- )        \ fs.add wants the text in one piece
  >r >r fe.b @ fe.len r> r> fs.add ;
: fe.put ( c-addr u -- f )        \ write the text to file c-addr u; true: done
  fe.e @ fe.g @ fe.tail move      \ close the gap
  ['] fe.write catch dup if nip nip then
  fe.g @ fe.e @ fe.tail move      \ and open it again
  0= dup if false fe.chg ! s" saved" else s" NOT saved" then fe.say
  fe.redraw ;
: fe.save ( -- ) fe.nm fe.nu @ fe.put drop ;
: fe.yes? ( c-addr u -- f )       \ a question, y or n
  fe.say fe.status key dup [char] y = swap [char] Y = or s" " fe.say ;
: fe.ask ( c-addr u -- u' )       \ a question; the answer in fe.in, 0: cancelled
  0 fe.rows fe.xy fe.clr type
  0 begin key dup $0D <> while
    dup $07 = if 2drop 0 exit then
    dup $08 = over $7F = or if
      drop dup if 1- 8 emit space 8 emit then
    else
      2dup bl $7F within swap fe.w #20 - < and
      if dup emit over fe.in + c! 1+ else drop then
    then
  repeat drop ;
: fe.saveas ( -- )                \ the text goes on under the new name
  s" write to file: " fe.ask dup 0= if drop exit then
  fe.in over fs.file? if
    2drop s" file exists: replace it? y/n" fe.yes? 0= if drop exit then
  then
  fe.in over fe.put if fe.in fe.nm 2 pick move fe.nu ! else drop then ;
: fe.lose? ( -- f )               \ no changes, or they may go
  fe.chg @ 0= if true exit then s" changed: go without saving? y/n" fe.yes? ;
: fe.quit ( -- ) fe.lose? if true fe.done ! then ;
: fe.fits? ( c-addr u -- f )      \ a new file, or one the buffer can hold
  fs.file? if nip fe.size u> 0= else true then ;
: fe.load ( -- )                  \ the file fe.nm, at the end of the buffer
  fe.b @ fe.g ! fe.z @ fe.e !
  0 fe.ln ! 0 fe.tl ! 0 fe.lf ! 0 fe.goal ! false fe.chg ! fe.redraw
  fe.nm fe.nu @ fs.file? 0= if s" new file" fe.say exit then
  fe.z @ over - dup fe.e ! swap move ;
: fe.visit ( -- )                 \ another file; the kill stays
  fe.lose? 0= if exit then
  s" open file: " fe.ask dup 0= if drop exit then
  fe.in over fe.fits? 0= if drop s" file too large" fe.say exit then
  fe.in fe.nm 2 pick move fe.nu ! fe.load ;
: fe.nop ( -- ) ;

\ --- search ---

: fe.pos ( -- n ) fe.g @ fe.b @ - ;
: fe.goto ( n -- )
  begin dup fe.pos < while fe.left repeat
  begin dup fe.pos > while fe.right repeat drop ;
: fe.lc ( c -- c' ) dup [char] A - #26 u< if $20 or then ;
: fe.same? ( a -- f )             \ the pattern at a, case ignored
  fe.pn @ 0 ?do
    dup i + c@ fe.lc fe.pt i + c@ fe.lc <> if drop false unloop exit then
  loop drop true ;
: fe.seek ( n -- )                \ to the next match, n or more characters on
  fe.e @ + begin dup fe.pn @ + fe.z @ u> 0= while
    dup fe.same? if
      fe.e @ - 0 ?do fe.right loop false fe.nf ! exit
    then 1+
  repeat drop true fe.nf ! s" not found" fe.say ;
: fe.again ( -- )                 \ C-s in a search
  fe.pn @ 0= if fe.po @ fe.pn ! 0 fe.seek exit then
  fe.nf @ if fe.home 0 else 1 then fe.seek ;
: fe.more ( c -- )                \ the pattern one longer
  fe.pn @ #40 < 0= if drop exit then
  fe.pt fe.pn @ + c! 1 fe.pn +! 0 fe.seek ;
: fe.less ( -- )                  \ one shorter, from where the search began
  fe.pn @ 1- 0 max fe.pn ! fe.so @ fe.goto false fe.nf !
  fe.pn @ if 0 fe.seek then ;

defer fe.look ( -- )              \ C-s: fe.search, after fe.do

\ --- keys ---
\ A key is one number: the character itself, or with a prefix added:
\ $100 ESC, $200 ESC [ or ESC O (the last character), $300 ESC [ n ~ (n),
\ $400 C-x.

: fe.param ( c -- n c' )          \ the first number of ESC [ n ; m x, and x
  0 swap begin dup [char] 0 - dup #10 u< while
    nip swap #10 * + key
  repeat drop
  begin dup $30 $40 within while drop key repeat ;
: fe.esc ( -- k )                 \ the rest of an ESC sequence
  key dup [char] O = if drop key $200 + exit then
  dup [char] [ <> if $100 + exit then
  drop key fe.param dup [char] ~ = if drop $300 + else nip $200 + then ;
: fe.key ( -- k )
  key dup #27 = if drop fe.esc exit then
  dup $18 = if drop key $400 + then ;

create fe.keys                    \ key, handler; 0 0 ends the table
$06 , ' fe.right ,
$02 , ' fe.left ,
$0E , ' fe.down ,
$10 , ' fe.up ,
$01 , ' fe.bol ,
$05 , ' fe.eol ,
$1A , ' fe.pgdn ,
$16 , ' fe.pgdn ,
$11 , ' fe.pgup ,
$04 , ' fe.del ,
$08 , ' fe.bs ,
$7F , ' fe.bs ,
$0D , ' fe.cr ,
$0A , ' fe.cr ,
$0F , ' fe.open ,
$0C , ' fe.redraw ,
$0B , ' fe.kill ,
$19 , ' fe.yank ,
$13 , ' fe.look ,
$07 , ' fe.nop ,
$176 , ' fe.pgup ,                \ M-v
$13C , ' fe.home ,                \ M-<
$13E , ' fe.end ,                 \ M->
$241 , ' fe.up ,                  \ ESC [ A
$242 , ' fe.down ,
$243 , ' fe.right ,
$244 , ' fe.left ,
$248 , ' fe.bol ,                 \ Home: ESC [ H, ESC O H
$246 , ' fe.eol ,                 \ End: ESC [ F, ESC O F
$301 , ' fe.bol ,                 \ Home: ESC [ 1 ~
$304 , ' fe.eol ,                 \ End: ESC [ 4 ~
$303 , ' fe.del ,                 \ Delete
$305 , ' fe.pgup ,
$306 , ' fe.pgdn ,
$401 , ' fe.home ,                \ C-x C-a
$405 , ' fe.end ,                 \ C-x C-e
$43C , ' fe.home ,                \ C-x <
$43E , ' fe.end ,                 \ C-x >
$46F , ' fe.open ,                \ C-x o
$413 , ' fe.save ,                \ C-x C-s
$477 , ' fe.saveas ,              \ C-x w
$417 , ' fe.saveas ,              \ C-x C-w
$406 , ' fe.visit ,               \ C-x C-f
$403 , ' fe.quit ,                \ C-x C-c
0 , 0 ,

: fe.find ( k -- xt | 0 )
  fe.keys begin dup cell+ @ while
    2dup @ = if nip cell+ @ exit then 2 cells +
  repeat 2drop 0 ;
: fe.text? ( k -- f )             \ a character to insert
  dup bl $7F within over #9 = or swap $80 $100 within or ;
: fe.do ( k -- )
  dup fe.find ?dup if nip execute exit then
  dup fe.text? if fe.ins else fe.bad ! then ;
: fe.search ( -- )
  fe.rd @ if fe.all then
  fe.pos fe.so ! 0 fe.pn ! false fe.nf ! true fe.sr !
  begin
    key? 0= if fe.draw then fe.key s" " fe.say
    dup $13 = if drop fe.again true else
    dup $08 = over $7F = or if drop fe.less true else
    dup bl $7F within if fe.more true else false then then then
  while repeat
  false fe.sr ! fe.pn @ ?dup if fe.po ! then
  fe.col fe.goal !
  dup $07 = if fe.so @ fe.goto then
  dup $07 = over $0D = or if drop else fe.do then ;
' fe.search is fe.look
: fe.step ( k -- )                \ one key, and what is left to redraw
  s" " fe.say 0 fe.bad ! false fe.vert !
  fe.kl @ fe.kc ! false fe.kl ! fe.ln @ >r
  fe.do
  fe.vert @ 0= if fe.col fe.goal ! then
  r> fe.ln @ <> fe.rd @ 1 = and if fe.all then ;
: fe.loop ( -- )                  \ no redraw while keys are waiting
  begin key? 0= if fe.draw then fe.key fe.step fe.done @ until ;

\ --- start ---

: fe.free ( -- addr )             \ free RAM above the RAM dictionary and pad
  memmode if dp.ram else dp then #1024 + aligned ;
: fe.ram ( -- )                   \ the text buffer, then the kill buffer
  fe.free dup fe.b ! fe.size + dup fe.z ! dup fe.kb ! fe.ksize +
  dp.ram.max u> abort" edit: not enough RAM" ;
: edit ( "name" -- )              \ edit a file of the file system
  parse-name dup 1 #256 within 0= abort" edit: name?"
  2dup fe.fits? 0= abort" edit: file too large"
  dup fe.nu ! fe.nm swap move
  fe.ram 0 fe.kn ! false fe.kl ! 0 fe.pn ! 0 fe.po ! false fe.sr !
  0 fe.mu ! 0 fe.bad ! false fe.done !
  fe.load
  ['] fe.loop catch
  0 fe.rows fe.xy fe.clr throw ;
