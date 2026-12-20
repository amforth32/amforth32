\ SPDX-License-Identifier: GPL-3.0-only
\ lib/fs-tar.frt: the ustar backend of the fs words (filesys.md section 4)
\
\ Needs lib/fs.frt (the format hooks and generic words), loaded first; in
\ the core as core/words/fs-tar.s (after fslib.s). fs.use-tar points the
\ hooks at the tar.* words and runs at load. tar.open tar.h, tar.close
\ tar.recover: a file streamed in over the console (amforth-shell
\ #fsappend). Split from lib/fs.frt 16 Dec 2026, no word changed.

\ ---------------------------------------------------------------------
\ ustar format (filesys.md section 4)

#512 constant tar.blk

: tar.round ( n -- n' ) #511 + #-512 and ;

\ sum of bytes
: tar.bsum ( addr u -- n ) 0 -rot bounds ?do i c@ + loop ;

\ value of an octal ASCII field (ends at the first non-digit)
: tar.octal ( c-addr u -- n )
   base @ >r #8 base !
   0 0 2swap >number 2drop drop
   r> base ! ;

\ header checksum: all 512 bytes, the checksum field counted as spaces
: tar.sum ( h -- n ) dup #512 tar.bsum swap #148 + #8 tar.bsum - #256 + ;

: tar.header? ( h -- f )
   dup #257 + #5 s" ustar" compare if drop false exit then
   dup tar.sum swap #148 + #8 tar.octal = ;

: tar.size ( h -- u ) #124 + #12 tar.octal ;

\ typeflag '0' or NUL: regular file
: tar.regular? ( h -- f ) #156 + c@ dup [char] 0 = swap 0= or ;

\ all 512 bytes at addr are c
: tar.blank? ( addr c -- f )
   swap #512 bounds ?do
      i c@ over <> if drop false unloop exit then
   loop drop true ;

\ address after entry h
: tar.after ( h -- addr ) dup tar.size tar.round + tar.blk + ;

\ From addr: true and the next header, or false and the end of the archive.
\ Ends at an erased block, an invalid block or fs.end. All-zero blocks
\ (tar's end marker) are skipped when erased bytes are not zero, so files
\ can be appended after an archive built on the PC.
\ address of the damaged block the last tar.scan stopped at, 0 if none
variable tar.bad

: tar.scan ( addr -- addr' f )
   0 tar.bad !
   begin
      dup tar.blk + fs.end u> if false exit then
      dup tar.header? if true exit then
      fs.erased if dup 0 tar.blank? else false then
   while
      tar.blk +
   repeat
   dup fs.erased tar.blank? 0= if dup tar.bad ! then     \ not erased: damaged
   false ;

: tar.seek ( addr -- h | 0 ) tar.scan 0= if drop 0 then ;

\ skip entries that are not regular files
: tar.reg ( h | 0 -- h | 0 )
   begin dup if dup tar.regular? 0= else false then while
      tar.after tar.seek
   repeat ;

: tar.valid? ( -- f )
   fs.end fs.start - tar.blk < if false exit then
   fs.start tar.header? ;

: tar.first ( -- h | 0 ) fs.start tar.seek tar.reg ;
: tar.next ( h -- h' | 0 ) tar.after tar.seek tar.reg ;

: tar.name ( h -- c-addr u )
   #100 0 ?do dup i + c@ 0= if i unloop exit then loop #100 ;

: tar.data ( h -- addr len ) dup tar.blk + swap tar.size ;

\ where the next entry goes
: tar.end ( -- addr ) fs.start begin tar.scan while tar.after repeat ;

: tar.free ( -- u ) fs.end tar.end - tar.blk - #-512 and 0 max ;

\ streaming append state (tar.open tar.h, tar.close, below; tar.add refuses
\ while an append is open; tar.format drops an open append)
variable tar.shdr                          \ header address, 0: none open
variable tar.sdst                          \ next address to program
variable tar.sleft                         \ bytes still to come
#16 nvariable tar.sline                    \ one decoded line, up to 64 bytes

\ empty the area; an append left open (interrupted transfer) is dropped
: tar.format ( -- )
   0 tar.shdr !
   fs.end fs.start ?do i flash.erase flash.page +loop ;

\ all len bytes at addr are erased
: tar.erased? ( addr len -- f )
   bounds ?do i c@ fs.erased <> if false unloop exit then loop true ;

: tar.bad? ( -- addr | 0 ) tar.bad @ ;

\ report: number of entries, how the walk ended, whether free space is erased
: tar.check ( -- )
   0 fs.start begin tar.scan while swap 1+ swap tar.after repeat   ( n end )
   swap . ." entries, "
   tar.bad @ ?dup if
      ." damaged block at " hex. drop
   else
      ." end at " dup hex. ." (free space "
      fs.end over - tar.erased? 0= if ." NOT " then ." erased)"
   then cr ;

\ writing a header
#128 nvariable tar.hbuf                  \ 512 bytes of RAM (snag 19)

\ n as u-1 octal digits, zero padded, then NUL
: tar.!oct ( n c-addr u -- )
   1- 2dup + 0 swap c!
   begin dup while
      1- 2dup + >r rot dup #7 and [char] 0 + r> c! #3 rshift -rot
   repeat
   2drop drop ;

\ ustar header in tar.hbuf for a regular file of len bytes
: tar.mkhdr ( len c-addr u -- )
   tar.hbuf #512 0 fill
   tar.hbuf swap move
   tar.hbuf #124 + #12 tar.!oct                 \ size
   #420 tar.hbuf #100 + #8 tar.!oct              \ mode 0644
   0 tar.hbuf #108 + #8 tar.!oct                \ uid
   0 tar.hbuf #116 + #8 tar.!oct                \ gid
   0 tar.hbuf #136 + #12 tar.!oct               \ mtime
   [char] 0 tar.hbuf #156 + c!                 \ regular file
   s" ustar" tar.hbuf #257 + swap move         \ magic, NUL from the fill
   [char] 0 tar.hbuf #263 + c!  [char] 0 tar.hbuf #264 + c!    \ version 00
   s" root" tar.hbuf #265 + swap move          \ uname
   s" root" tar.hbuf #297 + swap move          \ gname
   tar.hbuf #148 + #8 bl fill                   \ checksum: 6 digits NUL space
   tar.hbuf #512 tar.bsum tar.hbuf #148 + #7 tar.!oct ;

\ append a regular file entry; an older entry of the same name is hidden
\ The data is written first and the header last: until the header is
\ written its block is still erased, so the archive ends there and an
\ interrupted write leaves it as it was (the new entry just isn't there).
: tar.add ( addr len c-addr u -- )
   tar.shdr @ abort" fs: append open"
   dup 1 #100 within 0= abort" fs: name length not 1..99"
   2 pick tar.free u> abort" fs: no room"
   2 pick -rot tar.mkhdr                      ( addr len )
   tar.end                                    ( addr len h )
   dup 2 pick tar.round tar.blk + tar.erased? 0= abort" fs: area not erased at end"
   >r r@ tar.blk + swap fs.program            \ data
   tar.hbuf r> tar.blk fs.program ;           \ header last

\ ---------------------------------------------------------------------
\ streaming append, for files sent over the console (#fsappend, through
\ the hooks fs.open fs.h, fs.close fs.recover):
\   len s" name" tar.open   then   tar.h, <hex>   per line   then   tar.close
\ Each line is programmed at once (fs.program): every line but the last
\ carries whole cells. As in tar.add the header is programmed last, so an
\ interrupted append leaves the archive as it was; tar.recover then covers
\ the programmed blocks so that appending can go on. Do not use fs.add
\ while an append is open (both use tar.hbuf and the archive end).
\

\ value of the hex digit c; throws on anything else
: tar.hex ( c -- n )
   base @ >r hex digit? r> base ! 0= abort" fs: bad hex digit" ;

\ start an entry of len bytes; the data follows with tar.h,
: tar.open ( len c-addr u -- )
   tar.shdr @ abort" fs: append already open"
   dup 1 #100 within 0= abort" fs: name length not 1..99"
   2 pick tar.free u> abort" fs: no room"
   2 pick -rot tar.mkhdr                      ( len )
   tar.end                                    ( len h )
   dup 2 pick tar.round tar.blk + tar.erased? 0= abort" fs: area not erased at end"
   dup tar.blk + tar.sdst ! tar.shdr ! tar.sleft ! ;

\ the next bytes of the entry, as one word of hex digits (2 per byte)
: tar.h, ( "hex" -- )
   tar.shdr @ 0= abort" fs: no append open"
   parse-name dup 1 and abort" fs: odd number of hex digits"
   2/ dup tar.sleft @ u> abort" fs: more data than announced"
   dup #64 u> abort" fs: line over 64 bytes"
   dup cell 1- and over tar.sleft @ <> and abort" fs: not whole cells"
   dup >r 0 ?do                               ( c-addr )
      dup i 2* + c@ tar.hex #4 lshift
      over i 2* + 1+ c@ tar.hex or
      tar.sline i + c!
   loop drop r>                               ( n )
   tar.sline tar.sdst @ 2 pick fs.program
   dup tar.sdst +! negate tar.sleft +! ;

\ end the entry: all data there, then the header
: tar.close ( -- )
   tar.shdr @ 0= abort" fs: no append open"
   tar.sleft @ abort" fs: data missing"
   tar.hbuf tar.shdr @ tar.blk fs.program
   0 tar.shdr ! ;

\ after an interrupted append (or a reboot during one): a hidden entry
\ .partial over the programmed blocks after the archive end, so the free
\ space is erased again; nothing if nothing was programmed
: tar.recover ( -- )
   0 tar.shdr !
   tar.end dup tar.blk tar.erased? 0= abort" fs: end block not erased"
   dup tar.blk + fs.end                       ( h start a )
   begin 2dup u< while
      1- dup c@ fs.erased <> if               \ last programmed byte
         1+ over - nip                        ( h len )
         s" .partial" tar.mkhdr
         tar.hbuf swap tar.blk fs.program exit
      then
   repeat
   2drop drop ;

: fs.use-tar ( -- )
   ['] tar.valid? is fs.valid?
   ['] tar.first  is fs.first
   ['] tar.next   is fs.next
   ['] tar.name   is fs.name
   ['] tar.data   is fs.data
   ['] tar.add    is fs.add
   ['] tar.format is fs.format
   ['] tar.free   is fs.free
   ['] tar.bad?   is fs.bad
   ['] tar.check  is fs.check
   ['] fs.list    is fs.dir
   ['] tar.open   is fs.open
   ['] tar.h,     is fs.h,
   ['] tar.close  is fs.close
   ['] tar.recover is fs.recover ;

fs.use-tar
