\ fsx.frt: step 3 of 3 (fsx-base, fsx-fat, fsx): the format hooks, each an
\ xdefer whose default is the FAT word already loaded (fsx-fat.frt), so the
\ hooks work at once and the transpiler writes each default into its DEFER
\ (no hand edit). Then the generic words of lib/fs.frt (fs.same? to the
\ end, unchanged), then fs.use-fat and fs.use-boot from lib/fs-fat.frt.

\ ---------------------------------------------------------------------
\ format hooks, FAT by default
' fat.valid? xdefer fs.valid? ( -- f )            \ area holds a valid archive
' fat.first xdefer fs.first ( -- h | 0 )          \ first file entry
' fat.next xdefer fs.next ( h -- h' | 0 )         \ next file entry
' fat.name xdefer fs.name ( h -- c-addr u )       \ name of an entry
' fat.data xdefer fs.data ( h -- addr len )       \ data of an entry, in place
' fat.add xdefer fs.add ( addr len c-addr u -- )  \ add file c-addr u holding addr len
' fat.format xdefer fs.format ( -- )              \ empty the area
' fat.free xdefer fs.free ( -- u )                \ largest file fs.add can still take
' fat.bad? xdefer fs.bad ( -- addr | 0 )          \ damaged block of the last walk, or 0
' fat.check xdefer fs.check ( -- )                \ report on the area
' fat.dir xdefer fs.dir ( -- )                    \ list the files
' fat.open xdefer fs.open ( len c-addr u -- )     \ start file c-addr u of len bytes
' fat.h, xdefer fs.h, ( "hex" -- )                \ its next bytes, hex digits
' fat.close xdefer fs.close ( -- )                \ end it: all data there
\ after a failed or cut fs.open .. fs.close
' fat.recover xdefer fs.recover ( -- )

\ ---------------------------------------------------------------------
\ generic words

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
\ back to the FAT after another backend, and the boot (from lib/fs-fat.frt)

: fs.use-fat ( -- )               \ the fs words on the FAT alone
  fat.mend
  ['] fat.dir is fs.dir
  ['] fat.valid? is fs.valid?
  ['] fat.first is fs.first
  ['] fat.next is fs.next
  ['] fat.name is fs.name
  ['] fat.data is fs.data
  ['] fat.add is fs.add
  ['] fat.format is fs.format
  ['] fat.free is fs.free
  ['] fat.bad? is fs.bad
  ['] fat.check is fs.check
  ['] fat.open is fs.open
  ['] fat.h, is fs.h,
  ['] fat.close is fs.close
  ['] fat.recover is fs.recover ;

: fs.use-boot ( -- )
  fat.mend fs.use-fat ;
