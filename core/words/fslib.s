# transpiling lib/fs.frt on 2026/12/13 13:37:21
# Hand edits after transpiling (redo them after any new transpile; the
# transpiler wrote none of these):
# - default XTs added to the 11 DEFERs, taken from the fs.use-tar pairs
#   (snag.md 17; as in the 9 Dec 2026 edit; fs.dir, the eleventh, added
#   16 Dec 2026: default XT_FSDOTLIST, snag.md 42)
# - by hand, not transpiled (16 Dec 2026, F9 step 3; lib/fs.frt has them):
#   the four stream hooks fs.open fs.h, fs.close fs.recover (DEFERs 12-15,
#   defaults the tar. words in fs-tar.s) and fs.bsum (as tar.bsum)
# - the ustar words (tar.*, fs.use-tar) moved out to core/words/fs-tar.s
#   on 16 Dec 2026, with their hand edits (lib/fs.frt split likewise into
#   lib/fs-tar.frt); the DEFER defaults here name XT_TAR... words there

# SPDX-License-Identifier: GPL-3.0-only
# lib/fs.frt: flash file system words, Forth prototype for core (filesys.md)
# 
# Generic words sit on a set of format hooks (DEFERs), so another archive
# format plugs in without touching them. Writing goes through the existing
# flash layer (!i, flash.erase, flash.page, flash.erased), which each target
# already provides (on QEMU: plain RAM stores):
# 
# generic words   fs.list fs.file? fs.file fs.cat fs.dump fs.find
# fs.included fs.include ...
# |  use only the format hooks
# format hooks    fs.valid? fs.first fs.next fs.name fs.data   (read)
# fs.add fs.format fs.free                     (write)
# fs.bad fs.check                              (damage)
# fs.dir                     (listing: fs.list for tar)
# fs.open fs.h, fs.close fs.recover   (streamed in: #fsappend)
# |  ustar implementation: tar.*  (fs.use-tar, lib/fs-tar.frt)
# flash layer     !i flash.erase flash.page flash.erased      (core/target)
# 
# The area (fs.start .. fs.end) must be flash.page aligned.
# fs.start and fs.end come from core (linker, core/words/fs.s).
# An entry handle h is backend specific (for ustar: the header address);
# 0 means "no entry".
# Updates are appends: the newest entry of a name wins, and a file is
# deleted by adding an empty entry ".wh.<name>" (whiteout).

# ================================================================================
# defer fs.valid?   ( -- f )                    \ area holds a valid archive
# ================================================================================
DEFER "fs.valid?", FSDOTVALIDQ, XT_TARDOTVALIDQ /* ( -- f ) area holds a valid archive */
/*
   ---------------------------------------------------------------------
   format hooks
*/
END FSDOTVALIDQ
# ================================================================================
# defer fs.first    ( -- h | 0 )                \ first file entry
# ================================================================================
DEFER "fs.first", FSDOTFIRST, XT_TARDOTFIRST /* ( -- h | 0 ) first file entry */
END FSDOTFIRST
# ================================================================================
# defer fs.next     ( h -- h' | 0 )             \ next file entry
# ================================================================================
DEFER "fs.next", FSDOTNEXT, XT_TARDOTNEXT /* ( h -- h' | 0 ) next file entry */
END FSDOTNEXT
# ================================================================================
# defer fs.name     ( h -- c-addr u )           \ name of an entry
# ================================================================================
DEFER "fs.name", FSDOTNAME, XT_TARDOTNAME /* ( h -- c-addr u ) name of an entry */
END FSDOTNAME
# ================================================================================
# defer fs.data     ( h -- addr len )           \ data of an entry, in place
# ================================================================================
DEFER "fs.data", FSDOTDATA, XT_TARDOTDATA /* ( h -- addr len ) data of an entry, in place */
END FSDOTDATA
# ==================================================================================
# defer fs.add      ( addr len c-addr u -- )    \ add file c-addr u holding addr len
# ==================================================================================
DEFER "fs.add", FSDOTADD, XT_TARDOTADD /* ( addr len c-addr u -- ) add file c-addr u holding addr len */
END FSDOTADD
# ================================================================================
# defer fs.format   ( -- )                      \ empty the area
# ================================================================================
DEFER "fs.format", FSDOTFORMAT, XT_TARDOTFORMAT /* ( -- ) empty the area */
END FSDOTFORMAT
# ==================================================================================
# defer fs.free     ( -- u )                    \ largest file fs.add can still take
# ==================================================================================
DEFER "fs.free", FSDOTFREE, XT_TARDOTFREE /* ( -- u ) largest file fs.add can still take */
END FSDOTFREE
# =================================================================================================
# defer fs.bad      ( -- addr | 0 )             \ damaged block the last walk stopped at, 0 if none
# =================================================================================================
DEFER "fs.bad", FSDOTBAD, XT_TARDOTBADQ /* ( -- addr | 0 ) damaged block the last walk stopped at, 0 if none */
END FSDOTBAD
# ================================================================================================
# defer fs.check    ( -- )                      \ report on the archive (entries, end, free space)
# ================================================================================================
DEFER "fs.check", FSDOTCHECK, XT_TARDOTCHECK /* ( -- ) report on the archive (entries, end, free space) */
END FSDOTCHECK
# ================================================================================================
# defer fs.dir      ( -- )                      \ list the files (fs.list for tar)
# ================================================================================================
DEFER "fs.dir", FSDOTDIR, XT_FSDOTLIST /* ( -- ) list the files (fs.list for tar; a backend may set its own) */
END FSDOTDIR
# ================================================================================================
# defer fs.open    ( len c-addr u -- )        \ start file c-addr u of len bytes
# ================================================================================================
DEFER "fs.open", FSDOTOPEN, XT_TARDOTOPEN /* ( len c-addr u -- ) start file c-addr u of len bytes */
END FSDOTOPEN
# ================================================================================================
# defer fs.h,      ( "hex" -- )               \ its next bytes, hex digits
# ================================================================================================
DEFER "fs.h,", FSDOTHCOMMA, XT_TARDOTHCOMMA /* ( "hex" -- ) its next bytes, hex digits */
END FSDOTHCOMMA
# ================================================================================================
# defer fs.close   ( -- )                     \ end it: all data there
# ================================================================================================
DEFER "fs.close", FSDOTCLOSE, XT_TARDOTCLOSE /* ( -- ) end it: all data there */
END FSDOTCLOSE
# ================================================================================================
# defer fs.recover ( -- )                     \ after a failed or cut fs.open .. fs.close
# ================================================================================================
DEFER "fs.recover", FSDOTRECOVER, XT_TARDOTRECOVER /* ( -- ) after a failed or cut fs.open .. fs.close */
END FSDOTRECOVER

# ---------------------------------------------------------------------
# generic words

# ================================================================================
# : fs.erased ( -- c ) flash.erased $ff and ;
# ================================================================================
COLON "fs.erased", FSDOTERASED
/*
   value of an erased byte in the area
*/
.word XT_FLASH_ERASED, XT_DOLITERAL, 0xFF, XT_AND, XT_EXIT
END FSDOTERASED

# ================================================================================
# : fs.cell@ ( addr n -- x )
# ================================================================================
COLON "fs.cell@", FSDOTCELLAT
/*
   n (1..cell) bytes from addr as a little-endian cell, the rest 0
*/
    # 0 swap 0 ?do over i + c@ i #8 * lshift or loop nip ;
    .word XT_ZERO, XT_SWAP, XT_ZERO, XT_QDOCHECK, XT_DOCONDBRANCH, 1f, XT_DODO
2:  .word XT_OVER, XT_I, XT_PLUS, XT_CFETCH, XT_I, XT_DOLITERAL, 0x8, XT_STAR, XT_LSHIFT, XT_OR, XT_DOLOOP, 2b
1:  .word XT_NIP, XT_EXIT
END FSDOTCELLAT

# ================================================================================
# : fs.program ( src dst len -- )
# ================================================================================
COLON "fs.program", FSDOTPROGRAM
/*
   write len bytes from src to the area at dst (cell aligned, erased)
   with !i; a partial last cell is padded with zero bytes
*/
    # dup 0 ?do
    .word XT_DUP, XT_ZERO, XT_QDOCHECK, XT_DOCONDBRANCH, 1f, XT_DODO
2: 
      # 2 pick i +  over i - cell min  fs.cell@
      .word XT_TWO, XT_PICK, XT_I, XT_PLUS, XT_OVER, XT_I, XT_MINUS, XT_CELL, XT_MIN, XT_FSDOTCELLAT
      # 2 pick i + !i
      .word XT_TWO, XT_PICK, XT_I, XT_PLUS, XT_STORE_I
    # cell +loop
    .word XT_CELL, XT_DOPLUSLOOP, 2b
1: 
    # drop 2drop ;
    .word XT_DROP, XT_2DROP, XT_EXIT
END FSDOTPROGRAM

# ================================================================================
# : fs.bsum ( addr u -- n ) 0 -rot bounds ?do i c@ + loop ;
# ================================================================================
COLON "fs.bsum", FSDOTBSUM
/*
   byte sum of addr u (#fsappend checks a file with it)
*/
.word XT_ZERO, XT_MROT, XT_BOUNDS, XT_QDOCHECK, XT_DOCONDBRANCH, 1f, XT_DODO
2: .word XT_I, XT_CFETCH, XT_PLUS, XT_DOLOOP, 2b
1: .word XT_EXIT
END FSDOTBSUM

# ================================================================================
# : fs.wh ( -- c-addr u ) s" .wh." ;
# ================================================================================
COLON "fs.wh", FSDOTWH
STRING ".wh."
.word XT_EXIT
END FSDOTWH

# ================================================================================
# : fs.wh? ( c-addr u e-addr eu -- f )
# ================================================================================
COLON "fs.wh?", FSDOTWHQ
/*
   entry name e-addr eu is the whiteout of name c-addr u
*/
    # dup 4 < if 2drop 2drop false exit then
    .word XT_DUP, XT_FOUR, XT_LESS, XT_DOCONDBRANCH, 1f, XT_2DROP, XT_2DROP, XT_FALSE, XT_FINISH
1: 
    # over 4 fs.wh compare if 2drop 2drop false exit then
    .word XT_OVER, XT_FOUR, XT_FSDOTWH, XT_COMPARE, XT_DOCONDBRANCH, 2f, XT_2DROP, XT_2DROP, XT_FALSE, XT_FINISH
2: 
    # 4 /string compare 0= ;
    .word XT_FOUR, XT_SLASHSTRING, XT_COMPARE, XT_ZEROEQUAL, XT_EXIT
END FSDOTWHQ

# ================================================================================
# : fs.same? ( c-addr u h -- f ) fs.name compare 0= ;
# ================================================================================
COLON "fs.same?", FSDOTSAMEQ
.word XT_FSDOTNAME, XT_COMPARE, XT_ZEROEQUAL, XT_EXIT
END FSDOTSAMEQ
# ================================================================================
# : fs.gone? ( c-addr u h -- f ) fs.name fs.wh? ;
# ================================================================================
COLON "fs.gone?", FSDOTGONEQ
.word XT_FSDOTNAME, XT_FSDOTWHQ, XT_EXIT
END FSDOTGONEQ

# ================================================================================
# : fs.find ( c-addr u -- h | 0 )
# ================================================================================
COLON "fs.find", FSDOTFIND
/*
   newest entry named c-addr u; 0 if none or deleted
*/
    # 0 fs.first                               ( c u found h )
    .word XT_ZERO, XT_FSDOTFIRST
    # begin ?dup while
1:  .word XT_QDUP, XT_DOCONDBRANCH, 2f
      # 2over 2 pick fs.same? if nip dup then
      .word XT_2OVER, XT_TWO, XT_PICK, XT_FSDOTSAMEQ, XT_DOCONDBRANCH, 3f, XT_NIP, XT_DUP
3: 
      # 2over 2 pick fs.gone? if nip 0 swap then
      .word XT_2OVER, XT_TWO, XT_PICK, XT_FSDOTGONEQ, XT_DOCONDBRANCH, 4f, XT_NIP, XT_ZERO, XT_SWAP
4: 
      # fs.next
      .word XT_FSDOTNEXT
    # repeat
    .word XT_DOBRANCH, 1b
2: 
    # nip nip ;
    .word XT_NIP, XT_NIP, XT_EXIT
END FSDOTFIND

# ================================================================================
# : fs.file? ( c-addr u -- addr len true | false )
# ================================================================================
COLON "fs.file?", FSDOTFILEQ
/*
   find a file by name
*/
    # fs.find dup if fs.data true then ;
    .word XT_FSDOTFIND, XT_DUP, XT_DOCONDBRANCH, 1f, XT_FSDOTDATA, XT_TRUE
1:  .word XT_EXIT
END FSDOTFILEQ

# ================================================================================
# : fs.file ( "name" -- addr len )
# ================================================================================
COLON "fs.file", FSDOTFILE
/*
   parsing form of fs.file?; throws -38 (non-existent file) if not found
*/
    # parse-name fs.file? 0= if #-38 throw then ;
    .word XT_PARSENAME, XT_FSDOTFILEQ, XT_ZEROEQUAL, XT_DOCONDBRANCH, 1f, XT_DOLITERAL, 0xFFFFFFDA, XT_THROW
1:  .word XT_EXIT
END FSDOTFILE

# ================================================================================
# : fs.printable ( c -- c' ) dup #9 = if exit then ?ascii ;
# ================================================================================
COLON "fs.printable", FSDOTPRINTABLE
/*
   c, or '.' if c is a control byte other than TAB, or above $7E
*/
.word XT_DUP, XT_DOLITERAL, 0x9, XT_EQUAL, XT_DOCONDBRANCH, 1f, XT_FINISH
1: .word XT_QASCII, XT_EXIT
END FSDOTPRINTABLE

# ================================================================================
# : fs.type ( addr len -- )
# ================================================================================
COLON "fs.type", FSDOTTYPE
/*
   type text; LF is printed with cr, so lines start at the left margin;
   other control bytes and bytes above $7E print as '.', so binary data
   can't upset the terminal (CR of CRLF line ends included)
*/
    # bounds ?do
    .word XT_BOUNDS, XT_QDOCHECK, XT_DOCONDBRANCH, 1f, XT_DODO
2: 
      # i c@ dup #10 = if drop cr else fs.printable emit then
      .word XT_I, XT_CFETCH, XT_DUP, XT_DOLITERAL, 0xA, XT_EQUAL, XT_DOCONDBRANCH, 3f, XT_DROP, XT_CR, XT_DOBRANCH, 4f
3:    .word XT_FSDOTPRINTABLE, XT_EMIT
4: 
    # loop ;
    .word XT_DOLOOP, 2b
1:  .word XT_EXIT
END FSDOTTYPE

# ================================================================================
# : fs.cated ( c-addr u -- )
# ================================================================================
COLON "fs.cated", FSDOTCATED
/*
   type the contents of a file; throws -38 (non-existent file) if not found
*/
    # fs.file? 0= if #-38 throw then fs.type ;
    .word XT_FSDOTFILEQ, XT_ZEROEQUAL, XT_DOCONDBRANCH, 1f, XT_DOLITERAL, 0xFFFFFFDA, XT_THROW
1:  .word XT_FSDOTTYPE, XT_EXIT
END FSDOTCATED

# ================================================================================
# : fs.cat ( "name" -- ) parse-name fs.cated ;
# ================================================================================
COLON "fs.cat", FSDOTCAT
/*
   parsing form of fs.cated
*/
.word XT_PARSENAME, XT_FSDOTCATED, XT_EXIT
END FSDOTCAT

# ================================================================================
# : fs.dumped ( c-addr u -- )
# ================================================================================
COLON "fs.dumped", FSDOTDUMPED
/*
   hex dump of a file, with dump: whole 16-byte lines, so up to 15 bytes
   after the end are shown too; throws -38 (non-existent file) if not found
*/
    # fs.file? 0= if #-38 throw then
    .word XT_FSDOTFILEQ, XT_ZEROEQUAL, XT_DOCONDBRANCH, 1f, XT_DOLITERAL, 0xFFFFFFDA, XT_THROW
1: 
    # ?dup if #15 + 4 rshift dump else drop then ;   \ empty file: print nothing
    .word XT_QDUP, XT_DOCONDBRANCH, 2f, XT_DOLITERAL, 0xF, XT_PLUS, XT_FOUR, XT_RSHIFT, XT_DUMP, XT_DOBRANCH, 3f
2:  .word XT_DROP
3:  .word XT_EXIT
END FSDOTDUMPED

# ================================================================================
# : fs.dump ( "name" -- ) parse-name fs.dumped ;
# ================================================================================
COLON "fs.dump", FSDOTDUMP
/*
   parsing form of fs.dumped
*/
.word XT_PARSENAME, XT_FSDOTDUMPED, XT_EXIT
END FSDOTDUMP

# ================================================================================
# : fs.live? ( h -- f ) dup fs.name fs.find = ;
# ================================================================================
COLON "fs.live?", FSDOTLIVEQ
/*
   entry h is the current copy of its file
*/
.word XT_DUP, XT_FSDOTNAME, XT_FSDOTFIND, XT_EQUAL, XT_EXIT
END FSDOTLIVEQ

# ================================================================================
# : fs.list ( -- )
# ================================================================================
COLON "fs.list", FSDOTLIST
/*
   list the files: size and name; names starting with . are hidden
   (the generic listing, fs.dir under fs.use-tar; fs.live? hands fs.name's
   string to fs.find, so a backend that builds names in a buffer needs its
   own listing: snag 42)
*/
    # fs.first
    .word XT_FSDOTFIRST
    # begin ?dup while
1:  .word XT_QDUP, XT_DOCONDBRANCH, 2f
      # dup fs.name drop c@ [char] . <> if
      .word XT_DUP, XT_FSDOTNAME, XT_DROP, XT_CFETCH, XT_DOLITERAL, 0x2E, XT_NOTEQUAL, XT_DOCONDBRANCH, 3f
         # dup fs.live? if
         .word XT_DUP, XT_FSDOTLIVEQ, XT_DOCONDBRANCH, 3f
            # dup fs.data nip #8 u.r space dup fs.name type cr
            .word XT_DUP, XT_FSDOTDATA, XT_NIP, XT_DOLITERAL, 0x8, XT_UDOTR, XT_SPACE, XT_DUP, XT_FSDOTNAME, XT_TYPE, XT_CR
         # then
3:    # then
      # fs.next
      .word XT_FSDOTNEXT
    # repeat
    .word XT_DOBRANCH, 1b
2: 
    # fs.bad ?dup if ." fs: damaged entry at " hex. cr then ;
    .word XT_FSDOTBAD, XT_QDUP, XT_DOCONDBRANCH, 4f
    STRING "fs: damaged entry at "
    .word XT_TYPE, XT_HEXDOT, XT_CR
4:  .word XT_EXIT
END FSDOTLIST

# ================================================================================
# : fs.delete ( c-addr u -- )
# ================================================================================
COLON "fs.delete", FSDOTDELETE
/*
   delete a file (adds a whiteout entry); throws -38 if not found
   the whiteout name ".wh.<name>" is 4 characters longer than the name
*/
    # 2dup fs.find 0= if 2drop #-38 throw then
    .word XT_2DUP, XT_FSDOTFIND, XT_ZEROEQUAL, XT_DOCONDBRANCH, 1f, XT_2DROP, XT_DOLITERAL, 0xFFFFFFDA, XT_THROW
1: 
    # dup #4 + #99 > abort" fs: name too long to delete (max 95)"
    .word XT_DUP, XT_DOLITERAL, 0x4, XT_PLUS, XT_DOLITERAL, 0x63, XT_GREATER
    STRING "fs: name too long to delete (max 95)"
    .word XT_QABORT
    # fs.wh pad swap move
    .word XT_FSDOTWH, XT_PAD, XT_SWAP, XT_MOVE
    # tuck pad 4 + swap move
    .word XT_TUCK, XT_PAD, XT_FOUR, XT_PLUS, XT_SWAP, XT_MOVE
    # pad swap 4 +  0 0 2swap fs.add ;
    .word XT_PAD, XT_SWAP, XT_FOUR, XT_PLUS, XT_ZERO, XT_ZERO, XT_2SWAP, XT_FSDOTADD, XT_EXIT
END FSDOTDELETE

# ---------------------------------------------------------------------
# loading Forth source from a file: fs.included fs.include
# 
# Like quit for the terminal: source and refill are pointed at the file and
# it is interpreted one line at a time. Lines are parsed in place in the
# file data (no copy, no length limit). A line ends at LF; a CR before the
# LF is dropped, so CRLF files work. Tabs are not whitespace (as from the
# terminal, where accept turns them into spaces): don't use them.
# The state of the file being read is saved on the return stack, so a file
# can include another file. On an error the file name and line number are
# printed (by the innermost file only), source and refill are restored,
# and the error is thrown on.
# Each level of nesting takes 18 cells of return stack; normal interpreting
# about 28. fs.imax levels fit a 128-cell return stack (returnstack_size in
# the target's config.inc; the core default of 40 cells fits none). Deeper
# nesting is refused, as an overflow would silently corrupt the TIB.

# ================================================================================
# variable fs.iline     \ current line
# ================================================================================
VARIABLE "fs.iline", FSDOTILINE
END FSDOTILINE
# ================================================================================
# variable fs.ilen
# ================================================================================
VARIABLE "fs.ilen", FSDOTILEN
END FSDOTILEN
# ================================================================================
# variable fs.inext     \ start of the next line
# ================================================================================
VARIABLE "fs.inext", FSDOTINEXT
END FSDOTINEXT
# ================================================================================
# variable fs.iend      \ end of the file data
# ================================================================================
VARIABLE "fs.iend", FSDOTIEND
END FSDOTIEND
# ================================================================================
# variable fs.inum      \ line number of the current line
# ================================================================================
VARIABLE "fs.inum", FSDOTINUM
END FSDOTINUM
# ================================================================================
# variable fs.iname     \ file name, for error messages
# ================================================================================
VARIABLE "fs.iname", FSDOTINAME
END FSDOTINAME
# ================================================================================
# variable fs.inamelen
# ================================================================================
VARIABLE "fs.inamelen", FSDOTINAMELEN
END FSDOTINAMELEN
# ================================================================================
# variable fs.ireported \ an error has been reported
# ================================================================================
VARIABLE "fs.ireported", FSDOTIREPORTED
END FSDOTIREPORTED
# ================================================================================
# variable fs.idepth    \ files being included
# ================================================================================
VARIABLE "fs.idepth", FSDOTIDEPTH
END FSDOTIDEPTH
# ================================================================================
# #5 constant fs.imax   \ maximum nesting (128-cell return stack)
# ================================================================================
CONSTANT "fs.imax", FSDOTIMAX, 0x5
END FSDOTIMAX

# ================================================================================
# : fs.source ( -- addr u ) fs.iline @ fs.ilen @ ;
# ================================================================================
COLON "fs.source", FSDOTSOURCE
.word XT_FSDOTILINE, XT_FETCH, XT_FSDOTILEN, XT_FETCH, XT_EXIT
END FSDOTSOURCE

# ================================================================================
# : fs.refill ( -- f )
# ================================================================================
COLON "fs.refill", FSDOTREFILL
/*
   next line of the file; false at the end of the file
*/
    # fs.inext @ fs.iend @ over -            ( addr rest )
    .word XT_FSDOTINEXT, XT_FETCH, XT_FSDOTIEND, XT_FETCH, XT_OVER, XT_MINUS
    # dup 0= if 2drop false exit then
    .word XT_DUP, XT_ZEROEQUAL, XT_DOCONDBRANCH, 1f, XT_2DROP, XT_FALSE, XT_FINISH
1: 
    # #10 cscan                              ( addr len )
    .word XT_DOLITERAL, 0xA, XT_CSCAN
    # 2dup + 1+ fs.iend @ min fs.inext !     \ past the LF (or at the end)
    .word XT_2DUP, XT_PLUS, XT_1PLUS, XT_FSDOTIEND, XT_FETCH, XT_MIN, XT_FSDOTINEXT, XT_STORE
    # dup if 2dup + 1- c@ #13 = if 1- then then   \ drop the CR of CRLF
    .word XT_DUP, XT_DOCONDBRANCH, 2f, XT_2DUP, XT_PLUS, XT_1MINUS, XT_CFETCH, XT_DOLITERAL, 0xD, XT_EQUAL, XT_DOCONDBRANCH, 2f, XT_1MINUS
2: 
    # fs.ilen ! fs.iline !
    .word XT_FSDOTILEN, XT_STORE, XT_FSDOTILINE, XT_STORE
    # 0 >in !  1 fs.inum +!  true ;
    .word XT_ZERO, XT_TO_IN, XT_STORE, XT_ONE, XT_FSDOTINUM, XT_PLUSSTORE, XT_TRUE, XT_EXIT
END FSDOTREFILL

# ================================================================================
# : fs.lines ( -- ) begin refill while interpret repeat ;
# ================================================================================
COLON "fs.lines", FSDOTLINES
1: .word XT_REFILL, XT_DOCONDBRANCH, 2f, XT_INTERPRET, XT_DOBRANCH, 1b
2: .word XT_EXIT
END FSDOTLINES

# ================================================================================
# : fs.where ( -- )
# ================================================================================
COLON "fs.where", FSDOTWHERE
    # ."  in " fs.iname @ fs.inamelen @ type ."  line " fs.inum @ u. ;
    STRING " in "
    .word XT_TYPE, XT_FSDOTINAME, XT_FETCH, XT_FSDOTINAMELEN, XT_FETCH, XT_TYPE
    STRING " line "
    .word XT_TYPE, XT_FSDOTINUM, XT_FETCH, XT_UDOT, XT_EXIT
END FSDOTWHERE

# ================================================================================
# : fs.included ( i*x c-addr u -- j*x )
# ================================================================================
COLON "fs.included", FSDOTINCLUDED
/*
   interpret the Forth source in file c-addr u; throws -38 if not found
*/
    # 2dup fs.file? 0= if 2drop #-38 throw then          ( c u addr len )
    .word XT_2DUP, XT_FSDOTFILEQ, XT_ZEROEQUAL, XT_DOCONDBRANCH, 1f, XT_2DROP, XT_DOLITERAL, 0xFFFFFFDA, XT_THROW
1: 
    # fs.idepth @ fs.imax < 0= abort" fs: includes nested too deep (max 5)"
    .word XT_FSDOTIDEPTH, XT_FETCH, XT_FSDOTIMAX, XT_LESS, XT_ZEROEQUAL
    STRING "fs: includes nested too deep (max 5)"
    .word XT_QABORT
    # ['] source defer@ >r  ['] refill defer@ >r  >in @ >r
    .word XT_DOXLITERAL, XT_SOURCE, XT_DEFER_FETCH, XT_TO_R, XT_DOXLITERAL, XT_REFILL, XT_DEFER_FETCH, XT_TO_R, XT_TO_IN, XT_FETCH, XT_TO_R
    # fs.iline @ >r  fs.ilen @ >r  fs.inext @ >r  fs.iend @ >r
    .word XT_FSDOTILINE, XT_FETCH, XT_TO_R, XT_FSDOTILEN, XT_FETCH, XT_TO_R, XT_FSDOTINEXT, XT_FETCH, XT_TO_R, XT_FSDOTIEND, XT_FETCH, XT_TO_R
    # fs.inum @ >r  fs.iname @ >r  fs.inamelen @ >r
    .word XT_FSDOTINUM, XT_FETCH, XT_TO_R, XT_FSDOTINAME, XT_FETCH, XT_TO_R, XT_FSDOTINAMELEN, XT_FETCH, XT_TO_R
    # over + fs.iend !  fs.inext !  fs.inamelen !  fs.iname !
    .word XT_OVER, XT_PLUS, XT_FSDOTIEND, XT_STORE, XT_FSDOTINEXT, XT_STORE, XT_FSDOTINAMELEN, XT_STORE, XT_FSDOTINAME, XT_STORE
    # 0 fs.inum !  0 fs.ilen !  0 fs.ireported !
    .word XT_ZERO, XT_FSDOTINUM, XT_STORE, XT_ZERO, XT_FSDOTILEN, XT_STORE, XT_ZERO, XT_FSDOTIREPORTED, XT_STORE
    # ['] fs.source is source  ['] fs.refill is refill
    .word XT_DOXLITERAL, XT_FSDOTSOURCE, XT_DOXLITERAL, XT_SOURCE, XT_DEFER_STORE, XT_DOXLITERAL, XT_FSDOTREFILL, XT_DOXLITERAL, XT_REFILL, XT_DEFER_STORE
    # 1 fs.idepth +!  ['] fs.lines catch  -1 fs.idepth +!
    .word XT_ONE, XT_FSDOTIDEPTH, XT_PLUSSTORE, XT_DOXLITERAL, XT_FSDOTLINES, XT_CATCH, XT_MINUSONE, XT_FSDOTIDEPTH, XT_PLUSSTORE
    # dup if fs.ireported @ 0= if fs.where true fs.ireported ! then then
    .word XT_DUP, XT_DOCONDBRANCH, 2f, XT_FSDOTIREPORTED, XT_FETCH, XT_ZEROEQUAL, XT_DOCONDBRANCH, 2f, XT_FSDOTWHERE, XT_TRUE, XT_FSDOTIREPORTED, XT_STORE
2: 
    # r> fs.inamelen !  r> fs.iname !  r> fs.inum !
    .word XT_R_FROM, XT_FSDOTINAMELEN, XT_STORE, XT_R_FROM, XT_FSDOTINAME, XT_STORE, XT_R_FROM, XT_FSDOTINUM, XT_STORE
    # r> fs.iend !  r> fs.inext !  r> fs.ilen !  r> fs.iline !
    .word XT_R_FROM, XT_FSDOTIEND, XT_STORE, XT_R_FROM, XT_FSDOTINEXT, XT_STORE, XT_R_FROM, XT_FSDOTILEN, XT_STORE, XT_R_FROM, XT_FSDOTILINE, XT_STORE
    # r> >in !  r> is refill  r> is source
    .word XT_R_FROM, XT_TO_IN, XT_STORE, XT_R_FROM, XT_DOXLITERAL, XT_REFILL, XT_DEFER_STORE, XT_R_FROM, XT_DOXLITERAL, XT_SOURCE, XT_DEFER_STORE
    # throw ;
    .word XT_THROW, XT_EXIT
END FSDOTINCLUDED

# ================================================================================
# : fs.include ( i*x "name" -- j*x ) parse-name fs.included ;
# ================================================================================
COLON "fs.include", FSDOTINCLUDE
/*
   parsing form of fs.included
*/
.word XT_PARSENAME, XT_FSDOTINCLUDED, XT_EXIT
END FSDOTINCLUDE
