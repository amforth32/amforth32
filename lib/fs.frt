\ SPDX-License-Identifier: GPL-3.0-only
\ lib/fs.frt: flash file system words, Forth prototype for core (filesys.md)
\
\ Generic words sit on a set of format hooks (DEFERs), so another archive
\ format plugs in without touching them. Writing goes through the existing
\ flash layer (!i, flash.erase, flash.page, flash.erased), which each target
\ already provides (on QEMU: plain RAM stores):
\
\   generic words   fs.list fs.file? fs.file fs.cat fs.dump fs.find
\                   fs.included fs.include ...
\       |  use only the format hooks
\   format hooks    fs.valid? fs.first fs.next fs.name fs.data   (read)
\                   fs.add fs.format fs.free                     (write)
\                   fs.bad fs.check                              (damage)
\                   fs.dir                     (listing: fs.list for tar)
\       |  ustar implementation: tar.*  (fs.use-tar)
\   flash layer     !i flash.erase flash.page flash.erased      (core/target)
\
\ The area (fs.start .. fs.end) must be flash.page aligned.
\ fs.start and fs.end come from core (linker, core/words/fs.s).
\ An entry handle h is backend specific (for ustar: the header address);
\ 0 means "no entry".
\ Updates are appends: the newest entry of a name wins, and a file is
\ deleted by adding an empty entry ".wh.<name>" (whiteout).

\ ---------------------------------------------------------------------
\ format hooks
defer fs.valid?   ( -- f )                    \ area holds a valid archive
defer fs.first    ( -- h | 0 )                \ first file entry
defer fs.next     ( h -- h' | 0 )             \ next file entry
defer fs.name     ( h -- c-addr u )           \ name of an entry
defer fs.data     ( h -- addr len )           \ data of an entry, in place
defer fs.add      ( addr len c-addr u -- )    \ add file c-addr u holding addr len
defer fs.format   ( -- )                      \ empty the area
defer fs.free     ( -- u )                    \ largest file fs.add can still take
defer fs.bad      ( -- addr | 0 )             \ damaged block the last walk stopped at, 0 if none
defer fs.check    ( -- )                      \ report on the archive (entries, end, free space)
defer fs.dir      ( -- )                      \ list the files (fs.list for tar)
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

: fs.wh ( -- c-addr u ) s" .wh." ;

\ entry name e-addr eu is the whiteout of name c-addr u
: fs.wh? ( c-addr u e-addr eu -- f )
   dup 4 < if 2drop 2drop false exit then
   over 4 fs.wh compare if 2drop 2drop false exit then
   4 /string compare 0= ;

: fs.same? ( c-addr u h -- f ) fs.name compare 0= ;
: fs.gone? ( c-addr u h -- f ) fs.name fs.wh? ;

\ newest entry named c-addr u; 0 if none or deleted
: fs.find ( c-addr u -- h | 0 )
   0 fs.first                               ( c u found h )
   begin ?dup while
      2over 2 pick fs.same? if nip dup then
      2over 2 pick fs.gone? if nip 0 swap then
      fs.next
   repeat
   nip nip ;

\ find a file by name
: fs.file? ( c-addr u -- addr len true | false )
   fs.find dup if fs.data true then ;

\ parsing form of fs.file?; throws -38 (non-existent file) if not found
: fs.file ( "name" -- addr len )
   parse-name fs.file? 0= if #-38 throw then ;

\ c, or '.' if c is a control byte other than TAB, or above $7E
: fs.printable ( c -- c' ) dup #9 = if exit then ?ascii ;

\ type text; LF is printed with cr, so lines start at the left margin;
\ other control bytes and bytes above $7E print as '.', so binary data
\ can't upset the terminal (CR of CRLF line ends included)
: fs.type ( addr len -- )
   bounds ?do
      i c@ dup #10 = if drop cr else fs.printable emit then
   loop ;

\ type the contents of a file; throws -38 (non-existent file) if not found
: fs.cated ( c-addr u -- )
   fs.file? 0= if #-38 throw then fs.type ;

\ parsing form of fs.cated
: fs.cat ( "name" -- ) parse-name fs.cated ;

\ hex dump of a file, with dump: whole 16-byte lines, so up to 15 bytes
\ after the end are shown too; throws -38 (non-existent file) if not found
: fs.dumped ( c-addr u -- )
   fs.file? 0= if #-38 throw then
   ?dup if #15 + 4 rshift dump else drop then ;   \ empty file: print nothing

\ parsing form of fs.dumped
: fs.dump ( "name" -- ) parse-name fs.dumped ;

\ entry h is the current copy of its file
: fs.live? ( h -- f ) dup fs.name fs.find = ;

\ list the files: size and name; names starting with . are hidden
\ (the generic listing, fs.dir under fs.use-tar; fs.live? hands fs.name's
\ string to fs.find, so a backend that builds names in a buffer needs its
\ own listing: snag 42)
: fs.list ( -- )
   fs.first
   begin ?dup while
      dup fs.name drop c@ [char] . <> if
         dup fs.live? if
            dup fs.data nip #8 u.r space dup fs.name type cr
         then
      then
      fs.next
   repeat
   fs.bad ?dup if ." fs: damaged entry at " hex. cr then ;

\ delete a file (adds a whiteout entry); throws -38 if not found
\ the whiteout name ".wh.<name>" is 4 characters longer than the name
: fs.delete ( c-addr u -- )
   2dup fs.find 0= if 2drop #-38 throw then
   dup #4 + #99 > abort" fs: name too long to delete (max 95)"
   fs.wh pad swap move
   tuck pad 4 + swap move
   pad swap 4 +  0 0 2swap fs.add ;

\ ---------------------------------------------------------------------
\ loading Forth source from a file: fs.included fs.include
\
\ Like quit for the terminal: source and refill are pointed at the file and
\ it is interpreted one line at a time. Lines are parsed in place in the
\ file data (no copy, no length limit). A line ends at LF; a CR before the
\ LF is dropped, so CRLF files work. Tabs are not whitespace (as from the
\ terminal, where accept turns them into spaces): don't use them.
\ The state of the file being read is saved on the return stack, so a file
\ can include another file. On an error the file name and line number are
\ printed (by the innermost file only), source and refill are restored,
\ and the error is thrown on.
\ Each level of nesting takes 18 cells of return stack; normal interpreting
\ about 28. fs.imax levels fit a 128-cell return stack (returnstack_size in
\ the target's config.inc; the core default of 40 cells fits none). Deeper
\ nesting is refused, as an overflow would silently corrupt the TIB.

variable fs.iline     \ current line
variable fs.ilen
variable fs.inext     \ start of the next line
variable fs.iend      \ end of the file data
variable fs.inum      \ line number of the current line
variable fs.iname     \ file name, for error messages
variable fs.inamelen
variable fs.ireported \ an error has been reported
variable fs.idepth    \ files being included
#5 constant fs.imax   \ maximum nesting (128-cell return stack)

: fs.source ( -- addr u ) fs.iline @ fs.ilen @ ;

\ next line of the file; false at the end of the file
: fs.refill ( -- f )
   fs.inext @ fs.iend @ over -            ( addr rest )
   dup 0= if 2drop false exit then
   #10 cscan                              ( addr len )
   2dup + 1+ fs.iend @ min fs.inext !     \ past the LF (or at the end)
   dup if 2dup + 1- c@ #13 = if 1- then then   \ drop the CR of CRLF
   fs.ilen ! fs.iline !
   0 >in !  1 fs.inum +!  true ;

: fs.lines ( -- ) begin refill while interpret repeat ;

: fs.where ( -- )
   ."  in " fs.iname @ fs.inamelen @ type ."  line " fs.inum @ u. ;

\ interpret the Forth source in file c-addr u; throws -38 if not found
: fs.included ( i*x c-addr u -- j*x )
   2dup fs.file? 0= if 2drop #-38 throw then          ( c u addr len )
   fs.idepth @ fs.imax < 0= abort" fs: includes nested too deep (max 5)"
   ['] source defer@ >r  ['] refill defer@ >r  >in @ >r
   fs.iline @ >r  fs.ilen @ >r  fs.inext @ >r  fs.iend @ >r
   fs.inum @ >r  fs.iname @ >r  fs.inamelen @ >r
   over + fs.iend !  fs.inext !  fs.inamelen !  fs.iname !
   0 fs.inum !  0 fs.ilen !  0 fs.ireported !
   ['] fs.source is source  ['] fs.refill is refill
   1 fs.idepth +!  ['] fs.lines catch  -1 fs.idepth +!
   dup if fs.ireported @ 0= if fs.where true fs.ireported ! then then
   r> fs.inamelen !  r> fs.iname !  r> fs.inum !
   r> fs.iend !  r> fs.inext !  r> fs.ilen !  r> fs.iline !
   r> >in !  r> is refill  r> is source
   throw ;

\ parsing form of fs.included
: fs.include ( i*x "name" -- j*x ) parse-name fs.included ;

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
\ streaming append, for files sent over the console (#fsappend):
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
   ['] fs.list    is fs.dir ;

fs.use-tar
