\ fs-fat.frt: a small FAT beside the tar file system (plan: common/fat.md).
\ Needs the file system words of the core (fs.* tar.*) and fat.start /
\ fat.end (words/fat.s, FATFLASH in pico2.ld).
\
\ The FAT is a backend under the fs words, through fs.frt's format hooks:
\ fs.use-fat points them at the FAT alone, fs.use-tar+fat at tar + FAT
\ (writes, and files streamed in with fs.open, go to the FAT), fs.use-tar
\ (lib/fs-tar.frt) at the tar alone. fs.use-boot, at power-up (the pico2
\ turnkey, before fs.boot): the FAT alone (F9 step 4: make uf2, fs-flash and
\ pico2w-fs.frt all fill the FAT). Under tar + FAT a walk goes through the
\ tar entries, then the FAT entries; fs.find takes the last match, so a FAT
\ file hides a tar file of the same name; fs.dir lists both through fat+dir.
\ fat.dir lists the FAT alone (size, date, time, name; names starting with .
\ hidden; the files, bytes, bytes free and directory entries free), tar.dir
\ the tar.
\
\ The FAT area holds standard FAT12 in sectors of one flash.page (mtools
\ reads and writes it: make fs-img / fs-flash / fat-get, make uf2); its size comes
\ from fat.start .. fat.end (n sectors; 512K of 4K: n = 128):
\   sector 0 boot sector, 1 journal, 2 journal flag (3 reserved sectors),
\   3 the FAT, 4 the root directory (one sector: 128 entries of 32 bytes
\   at 4K), 5 .. n-1 clusters 2 .. n-4 (one sector a cluster).
\ No subdirectories. Long names (VFAT): read, matched and written, up to
\ 255 characters, printable ASCII; the 8.3 alias is not matched. A name
\ that fits 8.3 is written as a plain entry; any other gets long-name
\ entries and the alias ~nnnnnnn.ext (n: its slot number). A file is used
\ only if its clusters are contiguous, so it is an addr len in flash like
\ a tar file; files the board writes always are.
\
\ Writing (fat.save, fat.delete; fs.add on the FAT): the data goes to
\ a free run of clusters first, then the new directory page is committed:
\ copied to the journal, the flag set, the directory page rewritten, the FAT
\ rebuilt from the directory (every file is contiguous, so the FAT follows
\ from the start clusters and sizes), the flag erased. fat.mend (run by
\ fs.use-fat and fs.use-tar+fat) finishes a commit a power cut stopped:
\ flag set, the journal to the directory, the FAT rebuilt. So a cut leaves
\ the old or the new state. Writing is refused while a file from the PC is
\ not contiguous.

\ --- layout ---

flash.page constant fat.sec        \ bytes a sector: one flash page
#32 constant fat.esz               \ bytes a directory entry
fat.sec fat.esz / constant fat.ents \ root directory entries: the root is one sector
: fat.n ( -- n ) fat.end fat.start - fat.sec / ;   \ sectors in the area
: fat.top ( -- c ) fat.n 3 - ;     \ first cluster past the area
#1024 constant fat.mapn            \ clusters fat.map can hold (4M of 4K sectors)
: fat.s ( n -- addr ) fat.sec * fat.start + ;   \ sector n of the area
: fat.boot ( -- addr ) 0 fat.s ;
: fat.fat ( -- addr ) 3 fat.s ;
: fat.root ( -- addr ) 4 fat.s ;
: fat.cl ( c -- addr ) 3 + fat.s ;               \ cluster c (2 is sector 5)

\ --- reading the area ---

: fat.w@ ( addr -- u ) dup c@ swap 1+ c@ #8 lshift or ;   \ 16 bits, any address
: fat.l@ ( addr -- u ) dup fat.w@ swap 2 + fat.w@ #16 lshift or ;
: fat.valid? ( -- f )             \ the boot sector describes the layout above
  fat.boot #11 + fat.w@ fat.sec =
  fat.boot #13 + c@ 1 = and
  fat.boot #14 + fat.w@ 3 = and
  fat.boot #16 + c@ 1 = and
  fat.boot #17 + fat.w@ fat.ents = and
  fat.boot #19 + fat.w@ fat.n = and
  fat.top fat.mapn > 0= and
  fat.boot #22 + fat.w@ 1 = and
  fat.boot #510 + fat.w@ $AA55 = and ;
: fat.ent ( c -- v )              \ FAT12 entry of cluster c
  dup dup 2/ + fat.fat + fat.w@ swap 1 and if 4 rshift else $FFF and then ;

\ --- directory entries: the handle h is the entry's address ---

: fat.clu ( h -- c ) #26 + fat.w@ ;
: fat.size ( h -- u ) #28 + fat.l@ ;
: fat.ncl ( u -- n ) fat.sec 1- + fat.sec / ;    \ clusters for u bytes
: fat.used? ( h -- f )            \ a file: not free, not a label, directory or long name
  dup c@ dup 0<> swap $E5 <> and swap #11 + c@ $18 and 0= and ;
: fat.ok? ( h -- f )              \ its clusters contiguous and in the area
  dup fat.size fat.ncl ?dup 0= if fat.clu 0= exit then
  swap fat.clu
  2dup + fat.top > if 2drop false exit then
  dup 2 < if 2drop false exit then
  swap 1- 0 ?do dup fat.ent over 1+ <> if drop false unloop exit then 1+ loop
  fat.ent $FF8 u< 0= ;
: fat.live? ( h -- f ) dup fat.used? if fat.ok? else drop false then ;
: fat.end? ( h -- f )             \ past the directory, or at its end mark
  dup fat.root fat.sec + u< 0= if drop true exit then c@ 0= ;
: fat.scan ( h -- h | 0 )         \ the first live entry at or after h
  begin dup fat.end? if drop 0 exit then dup fat.live? 0= while fat.esz + repeat ;
: fat.first ( -- h | 0 ) fat.valid? 0= if 0 exit then fat.root fat.scan ;
: fat.next ( h -- h' | 0 ) fat.esz + fat.scan ;
: fat.data ( h -- addr len ) dup fat.clu fat.cl swap fat.size ;

#260 buffer: fat.nb                \ fat.name: the name (20 long-name parts at most)
0 value fat.nl
0 value fat.lo                     \ fat.part: lower case?
: fat.nc ( c -- ) fat.nb fat.nl + c! fat.nl 1+ to fat.nl ;
: fat.part ( addr n lower -- )    \ n characters, spaces dropped
  to fat.lo 0 ?do
    dup i + c@ dup bl = if drop else
      fat.lo if dup [char] A [char] Z 1+ within if bl or then then fat.nc
    then
  loop drop ;

\ long names: parts before the 8.3 entry, the last part first; each holds
\ 13 characters (UTF-16) and the checksum of the 8.3 name
0 value fat.ck                     \ checksum the parts must carry
: fat.sum83 ( addr -- c )         \ checksum of the 11-byte 8.3 name at addr
  0 swap #11 bounds do dup 1 and 7 lshift swap 1 rshift + i c@ + $FF and loop ;
: fat.co ( k -- off )             \ offset of character k (0-12) in a part
  dup 5 < if 2* 1+ exit then
  dup #11 < if 5 - 2* #14 + exit then
  #11 - 2* #28 + ;
: fat.part? ( e k -- f )          \ e is part k of the name with checksum fat.ck
  over #11 + c@ $0F = >r over #13 + c@ fat.ck = r> and >r
  swap c@ dup $E5 <> swap $3F and rot = and r> and ;
: fat.parts ( h base -- n )       \ long-name parts of entry h (from base); 0: none
  over fat.sum83 to fat.ck
  #21 1 do
    over i fat.esz * - 2dup > if drop 2drop 0 unloop exit then
    dup i fat.part? 0= if drop 2drop 0 unloop exit then
    c@ $40 and if 2drop i unloop exit then
  loop 2drop 0 ;
: fat.lchars ( e -- )             \ the characters of part e into fat.nb
  #13 0 do
    dup i fat.co + fat.w@ dup 0= if 2drop unloop exit then
    dup bl $7F within 0= if drop [char] ? then fat.nc
  loop drop ;
: fat.lfn ( h -- c-addr u true | false ) \ the long name of entry h in flash
  dup fat.root fat.parts ?dup 0= if drop false exit then
  0 to fat.nl
  0 do dup i 1+ fat.esz * - fat.lchars loop
  drop fat.nb fat.nl true ;
: fat.held? ( e base -- f )       \ long-name entry e belongs to an 8.3 entry
  >r dup
  begin
    fat.esz + dup r@ fat.sec + u< 0= if 2drop r> drop false exit then
    dup #11 + c@ $0F <>
  until
  dup c@ dup 0= swap $E5 = or if 2drop r> drop false exit then
  tuck swap - fat.esz / swap r> fat.parts swap < 0= ;

: fat.name ( h -- c-addr u )      \ the long name, else the 8.3 name (case bits)
  dup fat.lfn if rot drop exit then
  0 to fat.nl
  dup 8 2 pick #12 + c@ 8 and fat.part
  dup 8 + c@ bl <> if
    [char] . fat.nc dup 8 + 3 2 pick #12 + c@ #16 and fat.part
  then drop fat.nb fat.nl ;

: fat.find ( c-addr u -- h | 0 )  \ the last live FAT entry named c-addr u
  0 fat.first
  begin ?dup while
    2over 2 pick fat.name compare 0= if nip dup then
    fat.next
  repeat nip nip ;
: fat.file? ( c-addr u -- addr len true | false ) \ in the FAT only
  fat.find dup if fat.data true then ;

\ --- writing: sectors, journal, FAT ---

flash.page buffer: fat.buf         \ a sector in RAM: directory, FAT or boot sector
$31544146 constant fat.magic       \ "FAT1": the journal flag is set
0 value fat.stop                   \ tests: stop a write after step n (fat.step)
: fat.step ( n -- ) fat.stop = abort" fat: stopped (test)" ;
[undefined] flash.program [if]     \ an image without it: one !i a cell (slow)
: flash.program ( src dst len -- ) fs.program ;
[then]
#256 buffer: fat.bb                \ fat.prog: a source in flash, a chunk at a time
: fat.prog ( src dst len -- )     \ flash.program, a source in the XIP window via fat.bb
  2 pick $F0000000 and $10000000 <> if flash.program exit then
  begin dup while
    >r over fat.bb r@ #256 min move
    fat.bb over r@ #256 min flash.program
    swap #256 + swap #256 + r> #256 - 0 max
  repeat drop 2drop ;
: fat.put ( src dst -- ) dup flash.erase fat.sec fat.prog ;   \ a whole sector
: fat.same? ( a1 a2 -- f )        \ two sectors alike (compare ignores case here)
  fat.sec 0 do
    over i + @ over i + @ <> if 2drop false unloop exit then
  cell +loop 2drop true ;
: fat.sum ( addr -- x ) 0 swap fat.sec bounds do i @ + cell +loop ;
: fat.w! ( u addr -- ) 2dup c! swap #8 rshift swap 1+ c! ;
: fat.l! ( u addr -- ) 2dup fat.w! swap #16 rshift swap 2 + fat.w! ;
: fat.in? ( h -- f )              \ the entry's clusters inside the area (FAT not read)
  dup fat.clu swap fat.size fat.ncl over + fat.top > 0= swap 2 < 0= and ;
: fat.ent! ( v c -- )             \ FAT12 entry of cluster c in fat.buf
  dup 2/ over + fat.buf + swap 1 and if
    over 4 lshift over c@ $0F and or over c!
    swap 4 rshift swap 1+ c!
  else
    2dup c! swap #8 rshift $0F and swap 1+
    dup c@ $F0 and rot or swap c!
  then ;
: fat.chain ( c n -- )            \ clusters c .. c+n-1 as one chain in fat.buf
  1- 0 ?do dup 1+ over fat.ent! 1+ loop $FFF swap fat.ent! ;
: fat.mkfat ( -- )                \ the FAT for the directory, into fat.buf
  fat.buf fat.sec 0 fill
  fat.boot #21 + c@ $F00 or 0 fat.ent! $FFF 1 fat.ent!
  fat.root
  begin dup fat.end? 0= while
    dup fat.used? over fat.in? and if
      dup fat.size fat.ncl ?dup if over fat.clu swap fat.chain then
    then fat.esz +
  repeat drop ;
: fat.clean? ( -- f )             \ every file contiguous: the FAT may be rebuilt
  fat.root
  begin dup fat.end? 0= while
    dup fat.used? if dup fat.ok? 0= if drop false exit then then fat.esz +
  repeat drop true ;
: fat.fix ( -- )                  \ the FAT rebuilt, written if it differs
  fat.mkfat fat.buf fat.fat fat.same? 0= if
    fat.fat flash.erase 5 fat.step fat.buf fat.fat fat.sec fat.prog 6 fat.step
  then ;
: fat.flag ( -- )                 \ the journal (sector 1) is complete
  2 fat.s flash.erase fat.magic 2 fat.s !i 1 fat.s fat.sum 2 fat.s cell+ !i ;
: fat.commit ( -- )               \ fat.buf, the new directory page, by the journal
  fat.buf 1 fat.s fat.put 1 fat.step fat.flag 2 fat.step
  fat.root flash.erase 3 fat.step fat.buf fat.root fat.sec fat.prog 4 fat.step
  fat.fix 2 fat.s flash.erase 7 fat.step ;
: fat.mend ( -- )                 \ finish a commit a power cut stopped
  fat.valid? 0= if exit then
  2 fat.s @ fat.magic <> if exit then
  2 fat.s cell+ @ 1 fat.s fat.sum = if
    1 fat.s fat.root fat.same? 0= if 1 fat.s fat.root fat.put then
    fat.fix
  then 2 fat.s flash.erase ;

\ --- writing: free space, names, files ---

fat.mapn buffer: fat.map           \ fat.mark: 1 for each cluster in use
: fat.mark ( -- )                 \ fat.map: the clusters of the files
  fat.map fat.top 0 fill
  fat.root
  begin dup fat.end? 0= while
    dup fat.used? over fat.in? and if
      dup fat.size fat.ncl 0 ?do 1 over fat.clu i + fat.map + c! loop
    then fat.esz +
  repeat drop ;
: fat.run ( n -- c | 0 )          \ the first free run of n clusters; 0 for none
  dup 0= if exit then
  fat.mark 0 fat.top 2 do
    i fat.map + c@ if drop 0 else 1+ then
    2dup = if drop i 1+ swap - unloop exit then
  loop 2drop 0 ;
: fat.total ( -- u )              \ bytes free in all
  fat.valid? 0= if 0 exit then
  fat.mark 0 fat.top 2 do i fat.map + c@ 0= if 1+ then loop fat.sec * ;
: fat.free ( -- u )               \ bytes of the largest free run
  fat.valid? 0= if 0 exit then
  fat.mark 0 0 fat.top 2 do
    i fat.map + c@ if drop 0 else 1+ then tuck max swap
  loop drop fat.sec * ;

#11 buffer: fat.n83                \ fat.8.3?: the name as in a directory entry
0 value fat.case                   \ ... its case bits (entry byte 12)
0 value fat.o                      \ fat.part!: offset of the part in fat.n83
0 value fat.lc                     \ ... lower case letters in the part
0 value fat.uc                     \ ... upper case letters in the part
0 value fat.x                      \ ... the name does not fit 8.3
: fat.ok-c? ( c -- f )            \ allowed in an 8.3 name
  dup [char] 0 [char] 9 1+ within
  over [char] A [char] Z 1+ within or
  over [char] a [char] z 1+ within or if drop true exit then
  >r s" !#$%&'()-@^_`{}~" 2dup r> cscan nip swap < nip ;
: fat.part! ( c-addr u max bit off -- ) \ one part of the name, upper case
  to fat.o >r over < over 0= or if 2drop r> drop true to fat.x exit then
  0 to fat.lc 0 to fat.uc
  0 ?do
    dup i + c@ dup fat.ok-c? 0= if true to fat.x then
    dup [char] A [char] Z 1+ within if true to fat.uc then
    dup [char] a [char] z 1+ within if true to fat.lc bl xor then
    fat.n83 fat.o + i + c!
  loop drop
  fat.lc fat.uc and if true to fat.x then
  r> fat.lc fat.uc 0= and if fat.case or to fat.case else drop then ;
: fat.8.3? ( c-addr u -- f )      \ "name.ext" fits 8.3: into fat.n83 and fat.case
  fat.n83 #11 bl fill 0 to fat.case false to fat.x
  2dup [char] . cscan nip
  2dup = if drop 8 8 0 fat.part! fat.x 0= exit then
  >r over r@ 8 8 0 fat.part!
  r> 1+ /string 3 #16 8 fat.part! fat.x 0= ;
: fat.lok-c? ( c -- f )           \ allowed in a long name
  dup bl $7F within 0= if drop false exit then
  dup [char] " = over $5C = or if drop false exit then
  >r s" */:<>?|" 2dup r> cscan nip swap < nip 0= ;
: fat.lname? ( c-addr u -- f )    \ a name the FAT can hold
  dup 1 #256 within 0= if 2drop false exit then
  bounds ?do i c@ fat.lok-c? 0= if unloop false exit then loop true ;
: fat.ext ( c-addr u -- c-addr2 u2 ) \ the text after the last ".", or empty
  2dup + >r 0 -rot bounds ?do i c@ [char] . = if drop i 1+ then loop
  ?dup if r> over - else r> 0 then ;
: fat.ext! ( c-addr u -- )        \ an alias extension: 1-3 8.3 characters, upper case
  dup 1 4 within 0= if 2drop exit then
  2dup bounds ?do i c@ fat.ok-c? 0= if 2drop unloop exit then loop
  0 do
    dup i + c@ dup [char] a [char] z 1+ within if bl xor then fat.n83 8 + i + c!
  loop drop ;
: fat.alias ( c-addr u slot -- )  \ fat.n83: ~nnnnnnn and the long name's extension
  fat.n83 #11 bl fill 0 to fat.case [char] ~ fat.n83 c!
  7 0 do #10 /mod swap [char] 0 + fat.n83 7 + i - c! loop drop
  fat.ext fat.ext! ;

\ in fat.buf, the new directory page
: fat.taken? ( -- f )             \ fat.n83 is the 8.3 name of an entry
  fat.ents 0 do
    i fat.esz * fat.buf + dup c@ dup 0<> swap $E5 <> and over #11 + c@ $0F <> and if
      #11 fat.n83 #11 compare 0= if true unloop exit then
    else drop then
  loop false ;
: fat.run? ( n -- off )           \ the first n free entries in a row
  0 fat.ents 0 do
    i fat.esz * fat.buf + c@ dup 0= swap $E5 = or if 1+ else drop 0 then
    2dup = if drop i 1+ swap - fat.esz * unloop exit then
  loop 2drop true abort" fat: directory full" ;
: fat.drop ( h base -- )          \ entry h and its long-name parts deleted
  over swap fat.parts 1+ 0 do $E5 over c! fat.esz - loop drop ;
: fat.tidy ( -- )                 \ long-name entries of no 8.3 entry deleted
  fat.ents 0 do
    i fat.esz * fat.buf +
    dup #11 + c@ $0F = over c@ dup 0<> swap $E5 <> and and if
      dup fat.buf fat.held? 0= if $E5 over c! then
    then drop
  loop ;
0 value fat.e                      \ fat.lpart: the entry
0 value fat.k                      \ ... the part number, from 1
: fat.lpart ( c-addr u k e -- )   \ part k of the long name c-addr u into entry e
  to fat.e to fat.k
  fat.e fat.esz 0 fill $0F fat.e #11 + c! fat.ck fat.e #13 + c!
  fat.k over #12 + #13 / = if $40 else 0 then fat.k or fat.e c!
  #13 0 do
    fat.k 1- #13 * i +
    2dup > if 2 pick + c@ else over = if 0 else $FFFF then then
    i fat.co fat.e + fat.w!
  loop 2drop ;
: fat.entry ( c n off -- )        \ fat.buf: the entry at off, fat.n83, start c, size n
  fat.buf + >r
  r@ fat.esz 0 fill fat.n83 r@ #11 move
  $20 r@ #11 + c! fat.case r@ #12 + c!
  $21 r@ #16 + fat.w! $21 r@ #18 + fat.w! $21 r@ #24 + fat.w!
  r@ #28 + fat.l! r> #26 + fat.w! ;
: fat.data! ( addr len c -- )     \ the data into clusters c ...
  fat.cl swap
  begin dup while
    over flash.erase
    >r 2dup r@ fat.sec min fat.prog
    fat.sec + swap fat.sec + swap r> fat.sec - 0 max
  repeat drop 2drop ;
: fat.write? ( -- )               \ abort unless the FAT can be written
  fat.valid? 0= abort" fat: no FAT (fat.format)"
  fat.mend
  fat.clean? 0= abort" fat: a file is not contiguous (fat.check; mend it on the PC)" ;

0 value fat.nm                     \ fat.save: the name
0 value fat.nu                     \ ... its length
0 value fat.old                    \ ... offset of the old entry, -1 for none
0 value fat.np                     \ ... long-name parts, 0 for an 8.3 name
: fat.name! ( c-addr u -- )       \ fat.save, fat.close: the name, its old entry
  fat.write? 2dup fat.lname? 0= abort" fat: bad name"
  2dup to fat.nu to fat.nm
  fat.find ?dup if fat.root - else -1 then to fat.old ;
: fat.place ( len -- c )          \ a free run for len bytes; 0 for len 0
  dup fat.ncl fat.run
  swap 0<> over 0= and abort" fat: no room" ;
: fat.dirent ( c len -- )         \ the entry of fat.name!'s name: start c, len bytes
  fat.root fat.buf fat.sec move
  fat.old 0< 0= if fat.old fat.buf + fat.buf fat.drop then
  fat.nm fat.nu fat.8.3? if 0 else fat.nu #12 + #13 / then to fat.np
  fat.np 1+ fat.run? fat.np fat.esz * +
  fat.np if
    fat.nm fat.nu 2 pick fat.esz / fat.alias
    fat.taken? abort" fat: alias in use"
    fat.n83 fat.sum83 to fat.ck
    fat.np 0 do fat.nm fat.nu i 1+ 3 pick i 1+ fat.esz * - fat.buf + fat.lpart loop
  then
  fat.entry fat.tidy fat.commit ;
: fat.save ( addr len c-addr u -- ) \ write or replace the FAT file c-addr u
  fat.name! dup fat.place
  >r 2dup r@ fat.data! #10 fat.step
  nip r> swap fat.dirent ;
: fat.delete ( c-addr u -- )      \ delete the FAT file c-addr u
  fat.write? fat.find ?dup 0= if #-38 throw then
  fat.root fat.buf fat.sec move
  fat.root - fat.buf + fat.buf fat.drop fat.tidy fat.commit ;
: fat.format ( -- )               \ an empty FAT in the area (its files are lost)
  1 fat.s flash.erase 2 fat.s flash.erase
  fat.buf fat.sec 0 fill fat.buf fat.root fat.put
  $FF0 0 fat.ent! $FFF 1 fat.ent! fat.buf fat.fat fat.put
  fat.buf fat.sec 0 fill
  $EB fat.buf c! $3C fat.buf 1+ c! $90 fat.buf 2 + c!
  fat.buf 3 + 8 bl fill s" AMFORTH" fat.buf 3 + swap move
  fat.sec fat.buf #11 + fat.w! 1 fat.buf #13 + c! 3 fat.buf #14 + fat.w!
  1 fat.buf #16 + c! fat.ents fat.buf #17 + fat.w! fat.n fat.buf #19 + fat.w!
  $F0 fat.buf #21 + c! 1 fat.buf #22 + fat.w! fat.n fat.buf #24 + fat.w!
  1 fat.buf #26 + fat.w! $29 fat.buf #38 + c!
  fat.buf #43 + #19 bl fill               \ label and type, blank padded
  s" NO NAME" fat.buf #43 + swap move s" FAT12" fat.buf #54 + swap move
  $AA55 fat.buf #510 + fat.w!
  fat.buf fat.boot fat.put ;

0 value fat.nf                     \ fat.check: files
0 value fat.nx                     \ ... not contiguous
0 value fat.nn                     \ ... with a long name
0 value fat.no                     \ ... long-name entries of no file
: fat.count ( h -- )              \ fat.check: entry h counted
  dup fat.used? if
    dup fat.ok? if fat.nf 1+ to fat.nf else fat.nx 1+ to fat.nx then
    dup fat.root fat.parts if fat.nn 1+ to fat.nn then
  then
  dup #11 + c@ $0F = over c@ $E5 <> and if
    dup fat.root fat.held? 0= if fat.no 1+ to fat.no then
  then drop ;
: fat.check ( -- )                \ report on the FAT area
  fat.valid? 0= if ." FAT: none (fat.format)" cr exit then
  0 to fat.nf 0 to fat.nx 0 to fat.nn 0 to fat.no
  fat.root begin dup fat.end? 0= while dup fat.count fat.esz + repeat drop
  ." FAT: " fat.nf u. ." files, " fat.nn u. ." long names"
  fat.nx ?dup if ." , " u. ." not contiguous (unused)" then
  fat.no ?dup if ." , " u. ." orphan long-name entries" then
  ." , " fat.total u. ." bytes free, largest run " fat.free u. cr ;

: fat.2 ( n -- ) 0 <# # # #> type ;
: fat.when ( h -- )               \ write date and time: yyyy-mm-dd hh:mm
  dup #24 + fat.w@
  dup 9 rshift #1980 + 0 <# # # # # #> type [char] - emit
  dup 5 rshift $F and fat.2 [char] - emit $1F and fat.2 space
  #22 + fat.w@ dup #11 rshift fat.2 [char] : emit 5 rshift $3F and fat.2 ;
: fat.slots ( -- n )              \ root directory entries free
  fat.valid? 0= if 0 exit then
  0 fat.ents 0 do fat.root i fat.esz * + c@ dup 0= swap $E5 = or if 1+ then loop ;
0 value fat.dn                     \ fat.dir: files listed
0 value fat.db                     \ ... their bytes
: fat.dir ( -- )                  \ the FAT files: size, date, time, name; a summary
  base @ >r decimal 0 to fat.dn 0 to fat.db
  fat.first
  begin ?dup while
    dup fat.name drop c@ [char] . <> if          \ names starting with . hidden
      dup fat.size dup #8 u.r space fat.db + to fat.db fat.dn 1+ to fat.dn
      dup fat.when space dup fat.name type cr
    then fat.next
  repeat cr
  fat.dn #8 u.r ."  files " fat.db #12 u.r ."  bytes" cr
  fat.total #8 u.r ."  bytes free, largest run " fat.free 0 u.r cr
  fat.slots #8 u.r ."  directory entries free of " fat.ents 0 u.r cr
  r> base ! ;

\ --- streamed in over the console (#fsappend: fs.open fs.h, fs.close) ---

\ len s" name" fat.open, then fat.h, <hex> per line, then fat.close. The
\ data goes to a free run, erased at fat.open, through a 256-byte RAM
\ buffer (one flash.program each); the directory entry comes last, in one
\ journaled commit (old file of the name replaced), so a cut or a
\ fat.recover leaves the directory as it was and the run free.
#256 buffer: fat.sb                \ the bytes not yet programmed
#260 buffer: fat.sname             \ the name (s" at the prompt is not kept)
0 value fat.snu                    \ ... its length
0 value fat.son                    \ a file is open
0 value fat.sc                     \ ... its first cluster
0 value fat.slen                   \ ... its length
0 value fat.sleft                  \ ... bytes still to come
0 value fat.sdst                   \ ... where fat.sb goes
0 value fat.sbn                    \ ... bytes in fat.sb
: fat.hex ( c -- n )              \ value of the hex digit c
  base @ >r hex digit? r> base ! 0= abort" fat: bad hex digit" ;
: fat.sflush ( -- )               \ fat.sb to flash
  fat.sbn if
    fat.sb fat.sdst fat.sbn flash.program
    fat.sdst fat.sbn + to fat.sdst 0 to fat.sbn
  then ;
: fat.sput ( c -- )               \ one byte into fat.sb
  fat.sb fat.sbn + c! fat.sbn 1+ to fat.sbn
  fat.sbn #256 = if fat.sflush then ;
: fat.open ( len c-addr u -- )    \ start the FAT file c-addr u of len bytes
  fat.son abort" fat: append already open"
  fat.write? 2dup fat.lname? 0= abort" fat: bad name"
  dup to fat.snu fat.sname swap move
  dup fat.place dup to fat.sc fat.cl to fat.sdst
  dup to fat.slen to fat.sleft 0 to fat.sbn
  fat.slen fat.ncl 0 ?do fat.sc i + fat.cl flash.erase loop
  true to fat.son ;
: fat.h, ( "hex" -- )             \ the next bytes, as hex digits (2 a byte)
  fat.son 0= abort" fat: no append open"
  parse-name dup 1 and abort" fat: odd number of hex digits"
  2/ dup fat.sleft u> abort" fat: more data than announced"
  dup fat.sleft swap - to fat.sleft
  0 ?do dup i 2* + c@ fat.hex 4 lshift over i 2* + 1+ c@ fat.hex or fat.sput loop
  drop ;
: fat.close ( -- )                \ the rest to flash, then the directory entry
  fat.son 0= abort" fat: no append open"
  fat.sleft abort" fat: data missing"
  fat.sflush false to fat.son
  fat.sname fat.snu fat.name! fat.sc fat.slen fat.dirent ;
: fat.recover ( -- ) false to fat.son 0 to fat.sbn ;   \ forget the open file

\ --- tar + FAT under the fs hooks ---

: fat.tar? ( h -- f ) fs.start fs.end within ;   \ a tar header, not a FAT entry
: fat+first ( -- h | 0 ) tar.first ?dup if exit then fat.first ;
: fat+next ( h -- h' | 0 )
  dup fat.tar? if tar.next ?dup 0= if fat.first then exit then fat.next ;
: fat+name ( h -- c-addr u ) dup fat.tar? if tar.name else fat.name then ;
: fat+data ( h -- addr len ) dup fat.tar? if tar.data else fat.data then ;
: fat+check ( -- ) tar.check fat.check ;
: fat+add ( addr len c-addr u -- ) \ to the FAT; a whiteout of a FAT file deletes it
  dup 4 > if over 4 fs.wh compare 0= if
    2dup 4 /string fat.find if 4 /string fat.delete 2drop exit then
    tar.add exit
  then then fat.save ;

#260 buffer: fat.lb                \ fat+dir: the name, out of fat.nb's way
: fat+dir ( -- )                  \ fs.dir on tar + FAT: fs.list passes fs.name
  fs.first                        \ to fs.find, which overwrites fat.nb (snag 42)
  begin ?dup while
    dup fs.name dup >r fat.lb swap move
    fat.lb c@ [char] . <> if
      fat.lb r@ fs.find over = if dup fs.data nip #8 u.r space fat.lb r@ type cr then
    then r> drop
    fs.next
  repeat ;
: fs.use-tar+fat ( -- )           \ the fs words on tar + FAT (fs.use-fat: FAT alone)
  fat.mend
  ['] fat+dir is fs.dir
  ['] tar.valid? is fs.valid?
  ['] fat+first is fs.first
  ['] fat+next is fs.next
  ['] fat+name is fs.name
  ['] fat+data is fs.data
  ['] fat+add is fs.add
  ['] tar.format is fs.format
  ['] fat.free is fs.free
  ['] tar.bad? is fs.bad
  ['] fat+check is fs.check
  ['] fat.open is fs.open
  ['] fat.h, is fs.h,
  ['] fat.close is fs.close
  ['] fat.recover is fs.recover ;

\ --- the FAT alone under the fs hooks ---

: fat.add ( addr len c-addr u -- ) \ to the FAT; a whiteout deletes the file
  dup 4 > if over 4 fs.wh compare 0= if
    4 /string 2dup fat.find if fat.delete else 2drop then 2drop exit
  then then fat.save ;
: fat.bad? ( -- 0 ) 0 ;            \ fs.bad: a FAT walk stops at no damaged block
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
: tar.dir ( -- )                  \ the tar files alone, then the hooks as they were
  ['] fs.first defer@ fs.use-tar fs.dir
  dup ['] fat+first = if fs.use-tar+fat then
  ['] fat.first = if fs.use-fat then ;

\ --- the boot ---

\ fs.use-boot, in the pico2 turnkey before fs.boot: finish or drop a cut
\ write, then the FAT alone. No boot.frt (or no valid FAT): fs.boot does
\ nothing, the prompt at once; refill with lib/pico2/pico2w-fs.frt or make uf2.
: fs.use-boot ( -- )
  fat.mend fs.use-fat ;

\ The tar boot.frt ends with fs.fat-boot: the FAT files join the fs words
\ and the FAT boot.frt, if there is one, runs (caught). fs.included finds
\ the FAT copy (the last match), so the tar boot.frt is not run again.
\ Booted from the FAT alone (fs.use-boot), fs.fat-boot does nothing: one
\ boot.frt serves both.
0 value fat.booting                \ fs.fat-boot runs once at a time
: fs.fat-boot ( -- )              \ fs.use-tar+fat, then boot.frt from the FAT
  ['] fs.first defer@ ['] fat.first = if exit then
  fs.use-tar+fat fat.booting if exit then
  s" boot.frt" fat.find 0= if exit then
  true to fat.booting
  s" boot.frt" ['] fs.included catch
  false to fat.booting
  ?dup if ." FAT boot.frt failed: " . cr 2drop then ;
