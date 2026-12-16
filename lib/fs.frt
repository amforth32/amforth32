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
\                   fs.open fs.h, fs.close fs.recover   (streamed in: #fsappend)
\       |  ustar implementation: tar.*  (fs.use-tar, lib/fs-tar.frt)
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
defer fs.open     ( len c-addr u -- )         \ start file c-addr u of len bytes
defer fs.h,       ( "hex" -- )                \ its next bytes, hex digits
defer fs.close    ( -- )                      \ end it: all data there
defer fs.recover  ( -- )                      \ after a failed or cut fs.open .. fs.close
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
