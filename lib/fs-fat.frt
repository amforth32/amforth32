\ fs-fat.frt: a small FAT beside the tar file system (plan: common/fat.md).
\ Needs the file system words of the core (fs.* tar.*) and fat.start /
\ fat.end (words/fat.s, FATFLASH in pico2.ld).
\
\ The FAT is a second backend under the fs words, through fs.frt's ten
\ format hooks: fs.use-fat points them at tar + FAT, fs.use-tar back at the
\ tar alone. A walk goes through the tar entries, then the FAT entries;
\ fs.find takes the last match, so a FAT file hides a tar file of the same
\ name. fs.include, fs.cat, fs.dir and fs.boot see both.
\
\ The FAT area holds standard FAT12 in 4K sectors (mtools reads and writes
\ it: make fat-img / fat-flash / fat-get):
\   sector 0 boot sector, 1 journal, 2 journal flag (3 reserved sectors),
\   3 the FAT, 4 the root directory (128 entries), 5-127 clusters 2-124.
\ 8.3 names, no subdirectories; long-name entries are skipped. A file is
\ used only if its clusters are contiguous, so it is an addr len in flash
\ like a tar file; files the board writes always are.
\
\ Writing (fat.save, fat.delete; fs.add under fs.use-fat): the data goes to
\ a free run of clusters first, then the new directory page is committed:
\ copied to the journal, the flag set, the directory page rewritten, the FAT
\ rebuilt from the directory (every file is contiguous, so the FAT follows
\ from the start clusters and sizes), the flag erased. fat.mend (run by
\ fs.use-fat) finishes a commit a power cut stopped: flag set, the journal
\ to the directory, the FAT rebuilt. So a cut leaves the old or the new
\ state. Writing is refused while a file from the PC is not contiguous.

\ --- layout ---

flash.page constant fat.sec        \ bytes a sector: one flash page
#128 constant fat.ents             \ root directory entries
#32 constant fat.esz               \ bytes a directory entry
#125 constant fat.top              \ first cluster past the area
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
  fat.boot #19 + fat.w@ #128 = and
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

#12 buffer: fat.nb                 \ fat.name: "name.ext"
0 value fat.nl
0 value fat.lo                     \ fat.part: lower case?
: fat.nc ( c -- ) fat.nb fat.nl + c! fat.nl 1+ to fat.nl ;
: fat.part ( addr n lower -- )    \ n characters, spaces dropped
  to fat.lo 0 ?do
    dup i + c@ dup bl = if drop else
      fat.lo if dup [char] A [char] Z 1+ within if bl or then then fat.nc
    then
  loop drop ;
: fat.name ( h -- c-addr u )      \ lower case where the entry says so (byte 12)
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
: fat.put ( src dst -- ) dup flash.erase fat.sec fs.program ;   \ a whole sector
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
    fat.fat flash.erase 5 fat.step fat.buf fat.fat fat.sec fs.program 6 fat.step
  then ;
: fat.flag ( -- )                 \ the journal (sector 1) is complete
  2 fat.s flash.erase fat.magic 2 fat.s !i 1 fat.s fat.sum 2 fat.s cell+ !i ;
: fat.commit ( -- )               \ fat.buf, the new directory page, by the journal
  fat.buf 1 fat.s fat.put 1 fat.step fat.flag 2 fat.step
  fat.root flash.erase 3 fat.step fat.buf fat.root fat.sec fs.program 4 fat.step
  fat.fix 2 fat.s flash.erase 7 fat.step ;
: fat.mend ( -- )                 \ finish a commit a power cut stopped
  fat.valid? 0= if exit then
  2 fat.s @ fat.magic <> if exit then
  2 fat.s cell+ @ 1 fat.s fat.sum = if
    1 fat.s fat.root fat.same? 0= if 1 fat.s fat.root fat.put then
    fat.fix
  then 2 fat.s flash.erase ;

\ --- writing: free space, names, files ---

#128 buffer: fat.map               \ fat.mark: 1 for each cluster in use
: fat.mark ( -- )                 \ fat.map: the clusters of the files
  fat.map #128 0 fill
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

#11 buffer: fat.n83                \ fat.8.3: the name as in a directory entry
0 value fat.case                   \ ... its case bits (entry byte 12)
0 value fat.o                      \ fat.part!: offset of the part in fat.n83
0 value fat.lc                     \ ... lower case letters in the part
0 value fat.uc                     \ ... upper case letters in the part
: fat.bad ( f -- ) abort" fat: not an 8.3 name (keep it in tar)" ;
: fat.ok-c? ( c -- f )            \ allowed in an 8.3 name
  dup [char] 0 [char] 9 1+ within
  over [char] A [char] Z 1+ within or
  over [char] a [char] z 1+ within or if drop true exit then
  >r s" !#$%&'()-@^_`{}~" 2dup r> cscan nip swap < nip ;
: fat.part! ( c-addr u max bit off -- ) \ one part of the name, upper case
  to fat.o >r over < fat.bad dup 0= fat.bad
  0 to fat.lc 0 to fat.uc
  0 ?do
    dup i + c@ dup fat.ok-c? 0= fat.bad
    dup [char] A [char] Z 1+ within if true to fat.uc then
    dup [char] a [char] z 1+ within if true to fat.lc bl xor then
    fat.n83 fat.o + i + c!
  loop drop
  r> fat.lc fat.uc 0= and if fat.case or to fat.case else drop then ;
: fat.8.3 ( c-addr u -- )         \ "name.ext" into fat.n83 and fat.case, or abort
  fat.n83 #11 bl fill 0 to fat.case
  2dup [char] . cscan nip
  2dup = if drop 8 8 0 fat.part! exit then
  >r over r@ 8 8 0 fat.part!
  r> 1+ /string 3 #16 8 fat.part! ;

: fat.slot ( c-addr u -- off )    \ the entry for the name: its own, or a free one
  fat.find ?dup if fat.root - exit then
  fat.ents 0 do
    i fat.esz * fat.root + c@ dup 0= swap $E5 = or if i fat.esz * unloop exit then
  loop true abort" fat: directory full" ;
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
    >r 2dup r@ fat.sec min fs.program
    fat.sec + swap fat.sec + swap r> fat.sec - 0 max
  repeat drop 2drop ;
: fat.write? ( -- )               \ abort unless the FAT can be written
  fat.valid? 0= abort" fat: no FAT (fat.format)"
  fat.mend
  fat.clean? 0= abort" fat: a file is not contiguous (fat.check; mend it on the PC)" ;

: fat.save ( addr len c-addr u -- ) \ write or replace the FAT file c-addr u
  fat.write? 2dup fat.8.3 fat.slot >r
  dup fat.ncl fat.run
  over 0<> over 0= and abort" fat: no room"
  >r 2dup r@ fat.data! #10 fat.step
  nip r> swap r>
  fat.root fat.buf fat.sec move fat.entry fat.commit ;
: fat.delete ( c-addr u -- )      \ delete the FAT file c-addr u
  fat.write? fat.find ?dup 0= if #-38 throw then
  fat.root fat.buf fat.sec move
  fat.root - fat.buf + $E5 swap c! fat.commit ;
: fat.format ( -- )               \ an empty FAT in the area (its files are lost)
  1 fat.s flash.erase 2 fat.s flash.erase
  fat.buf fat.sec 0 fill fat.buf fat.root fat.put
  $FF0 0 fat.ent! $FFF 1 fat.ent! fat.buf fat.fat fat.put
  fat.buf fat.sec 0 fill
  $EB fat.buf c! $3C fat.buf 1+ c! $90 fat.buf 2 + c!
  fat.buf 3 + 8 bl fill s" AMFORTH" fat.buf 3 + swap move
  fat.sec fat.buf #11 + fat.w! 1 fat.buf #13 + c! 3 fat.buf #14 + fat.w!
  1 fat.buf #16 + c! fat.ents fat.buf #17 + fat.w! #128 fat.buf #19 + fat.w!
  $F0 fat.buf #21 + c! 1 fat.buf #22 + fat.w! #128 fat.buf #24 + fat.w!
  1 fat.buf #26 + fat.w! $29 fat.buf #38 + c!
  fat.buf #43 + #19 bl fill               \ label and type, blank padded
  s" NO NAME" fat.buf #43 + swap move s" FAT12" fat.buf #54 + swap move
  $AA55 fat.buf #510 + fat.w!
  fat.buf fat.boot fat.put ;

: fat.check ( -- )                \ report on the FAT area
  fat.valid? 0= if ." FAT: none (fat.format)" cr exit then
  0 0 fat.root
  begin dup fat.end? 0= while
    dup fat.used? if dup fat.ok? if rot 1+ -rot else swap 1+ swap then then
    fat.esz +
  repeat drop
  ." FAT: " swap u. ." files" ?dup if ." , " u. ." not contiguous (unused)" then
  ." , " fat.total u. ." bytes free, largest run " fat.free u. cr ;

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

: fs.use-fat ( -- )               \ the fs words on tar + FAT (fs.use-tar: tar alone)
  fat.mend
  ['] tar.valid? is fs.valid?
  ['] fat+first is fs.first
  ['] fat+next is fs.next
  ['] fat+name is fs.name
  ['] fat+data is fs.data
  ['] fat+add is fs.add
  ['] tar.format is fs.format
  ['] fat.free is fs.free
  ['] tar.bad? is fs.bad
  ['] fat+check is fs.check ;

\ --- the second boot stage ---

\ The tar boot.frt ends with fs.fat-boot: the FAT files join the fs words
\ and the FAT boot.frt, if there is one, runs (caught). fs.included finds
\ the FAT copy (the last match), so the tar boot.frt is not run again.
0 value fat.booting                \ fs.fat-boot runs once at a time
: fs.fat-boot ( -- )              \ fs.use-fat, then boot.frt from the FAT
  fs.use-fat fat.booting if exit then
  s" boot.frt" fat.find 0= if exit then
  true to fat.booting
  s" boot.frt" ['] fs.included catch
  false to fat.booting
  ?dup if ." FAT boot.frt failed: " . cr 2drop then ;
