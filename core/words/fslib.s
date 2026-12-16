# transpiling lib/fs.frt on 2026/12/13 13:37:21
# Hand edits after transpiling (redo them after any new transpile; the
# transpiler wrote none of these):
# - default XTs added to the 11 DEFERs, taken from the fs.use-tar pairs
#   (snag.md 17; as in the 9 Dec 2026 edit; fs.dir, the eleventh, added
#   16 Dec 2026: default XT_FSDOTLIST, snag.md 42)
# - tar.hbuf: VARIABLE -> NVARIABLE "tar.hbuf", TARDOTHBUF, 128 (snag.md 19:
#   lib/fs.frt has #128 nvariable tar.hbuf, the count was dropped)
# - tar.sline: VARIABLE -> NVARIABLE "tar.sline", TARDOTSLINE, 16 (lib/fs.frt
#   #16 nvariable tar.sline; 4 bytes would let tar.h, overwrite RAM)
# - tar.format: 0 tar.shdr ! added by hand (13 Dec 2026), not transpiled;
#   lib/fs.frt has it, with the streaming state variables moved above
#   tar.format (here they stay further down: labels resolve forward)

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
# |  ustar implementation: tar.*  (fs.use-tar)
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

# ---------------------------------------------------------------------
# ustar format (filesys.md section 4)

# ================================================================================
# #512 constant tar.blk
# ================================================================================
CONSTANT "tar.blk", TARDOTBLK, 0x200
END TARDOTBLK

# ================================================================================
# : tar.round ( n -- n' ) #511 + #-512 and ;
# ================================================================================
COLON "tar.round", TARDOTROUND
.word XT_DOLITERAL, 0x1FF, XT_PLUS, XT_DOLITERAL, 0xFFFFFE00, XT_AND, XT_EXIT
END TARDOTROUND

# ================================================================================
# : tar.bsum ( addr u -- n ) 0 -rot bounds ?do i c@ + loop ;
# ================================================================================
COLON "tar.bsum", TARDOTBSUM
/*
   sum of bytes
*/
.word XT_ZERO, XT_MROT, XT_BOUNDS, XT_QDOCHECK, XT_DOCONDBRANCH, 1f, XT_DODO
2: .word XT_I, XT_CFETCH, XT_PLUS, XT_DOLOOP, 2b
1: .word XT_EXIT
END TARDOTBSUM

# ================================================================================
# : tar.octal ( c-addr u -- n )
# ================================================================================
COLON "tar.octal", TARDOTOCTAL
/*
   value of an octal ASCII field (ends at the first non-digit)
*/
    # base @ >r #8 base !
    .word XT_BASE, XT_FETCH, XT_TO_R, XT_DOLITERAL, 0x8, XT_BASE, XT_STORE
    # 0 0 2swap >number 2drop drop
    .word XT_ZERO, XT_ZERO, XT_2SWAP, XT_TO_NUMBER, XT_2DROP, XT_DROP
    # r> base ! ;
    .word XT_R_FROM, XT_BASE, XT_STORE, XT_EXIT
END TARDOTOCTAL

# ================================================================================
# : tar.sum ( h -- n ) dup #512 tar.bsum swap #148 + #8 tar.bsum - #256 + ;
# ================================================================================
COLON "tar.sum", TARDOTSUM
/*
   header checksum: all 512 bytes, the checksum field counted as spaces
*/
.word XT_DUP, XT_DOLITERAL, 0x200, XT_TARDOTBSUM, XT_SWAP, XT_DOLITERAL, 0x94, XT_PLUS, XT_DOLITERAL, 0x8, XT_TARDOTBSUM, XT_MINUS, XT_DOLITERAL, 0x100, XT_PLUS, XT_EXIT
END TARDOTSUM

# ================================================================================
# : tar.header? ( h -- f )
# ================================================================================
COLON "tar.header?", TARDOTHEADERQ
    # dup #257 + #5 s" ustar" compare if drop false exit then
    .word XT_DUP, XT_DOLITERAL, 0x101, XT_PLUS, XT_DOLITERAL, 0x5
    STRING "ustar"
    .word XT_COMPARE, XT_DOCONDBRANCH, 1f, XT_DROP, XT_FALSE, XT_FINISH
1: 
    # dup tar.sum swap #148 + #8 tar.octal = ;
    .word XT_DUP, XT_TARDOTSUM, XT_SWAP, XT_DOLITERAL, 0x94, XT_PLUS, XT_DOLITERAL, 0x8, XT_TARDOTOCTAL, XT_EQUAL, XT_EXIT
END TARDOTHEADERQ

# ================================================================================
# : tar.size ( h -- u ) #124 + #12 tar.octal ;
# ================================================================================
COLON "tar.size", TARDOTSIZE
.word XT_DOLITERAL, 0x7C, XT_PLUS, XT_DOLITERAL, 0xC, XT_TARDOTOCTAL, XT_EXIT
END TARDOTSIZE

# ================================================================================
# : tar.regular? ( h -- f ) #156 + c@ dup [char] 0 = swap 0= or ;
# ================================================================================
COLON "tar.regular?", TARDOTREGULARQ
/*
   typeflag '0' or NUL: regular file
*/
.word XT_DOLITERAL, 0x9C, XT_PLUS, XT_CFETCH, XT_DUP, XT_DOLITERAL, 0x30, XT_EQUAL, XT_SWAP, XT_ZEROEQUAL, XT_OR, XT_EXIT
END TARDOTREGULARQ

# ================================================================================
# : tar.blank? ( addr c -- f )
# ================================================================================
COLON "tar.blank?", TARDOTBLANKQ
/*
   all 512 bytes at addr are c
*/
    # swap #512 bounds ?do
    .word XT_SWAP, XT_DOLITERAL, 0x200, XT_BOUNDS, XT_QDOCHECK, XT_DOCONDBRANCH, 1f, XT_DODO
2: 
      # i c@ over <> if drop false unloop exit then
      .word XT_I, XT_CFETCH, XT_OVER, XT_NOTEQUAL, XT_DOCONDBRANCH, 3f, XT_DROP, XT_FALSE, XT_UNLOOP, XT_FINISH
3: 
    # loop drop true ;
    .word XT_DOLOOP, 2b
1:  .word XT_DROP, XT_TRUE, XT_EXIT
END TARDOTBLANKQ

# ================================================================================
# : tar.after ( h -- addr ) dup tar.size tar.round + tar.blk + ;
# ================================================================================
COLON "tar.after", TARDOTAFTER
/*
   address after entry h
*/
.word XT_DUP, XT_TARDOTSIZE, XT_TARDOTROUND, XT_PLUS, XT_TARDOTBLK, XT_PLUS, XT_EXIT
END TARDOTAFTER

# ================================================================================
# variable tar.bad
# ================================================================================
VARIABLE "tar.bad", TARDOTBAD
/*
   From addr: true and the next header, or false and the end of the archive.
   Ends at an erased block, an invalid block or fs.end. All-zero blocks
   (tar's end marker) are skipped when erased bytes are not zero, so files
   can be appended after an archive built on the PC.
   address of the damaged block the last tar.scan stopped at, 0 if none
*/
END TARDOTBAD

# ================================================================================
# : tar.scan ( addr -- addr' f )
# ================================================================================
COLON "tar.scan", TARDOTSCAN
    # 0 tar.bad !
    .word XT_ZERO, XT_TARDOTBAD, XT_STORE
    # begin
1:    # dup tar.blk + fs.end u> if false exit then
      .word XT_DUP, XT_TARDOTBLK, XT_PLUS, XT_FS_END, XT_UGREATER, XT_DOCONDBRANCH, 2f, XT_FALSE, XT_FINISH
2: 
      # dup tar.header? if true exit then
      .word XT_DUP, XT_TARDOTHEADERQ, XT_DOCONDBRANCH, 3f, XT_TRUE, XT_FINISH
3: 
      # fs.erased if dup 0 tar.blank? else false then
      .word XT_FSDOTERASED, XT_DOCONDBRANCH, 4f, XT_DUP, XT_ZERO, XT_TARDOTBLANKQ, XT_DOBRANCH, 5f
4:    .word XT_FALSE
5: 
    # while
    .word XT_DOCONDBRANCH, 6f
      # tar.blk +
      .word XT_TARDOTBLK, XT_PLUS
    # repeat
    .word XT_DOBRANCH, 1b
6: 
    # dup fs.erased tar.blank? 0= if dup tar.bad ! then     \ not erased: damaged
    .word XT_DUP, XT_FSDOTERASED, XT_TARDOTBLANKQ, XT_ZEROEQUAL, XT_DOCONDBRANCH, 7f, XT_DUP, XT_TARDOTBAD, XT_STORE
7: 
    # false ;
    .word XT_FALSE, XT_EXIT
END TARDOTSCAN

# ================================================================================
# : tar.seek ( addr -- h | 0 ) tar.scan 0= if drop 0 then ;
# ================================================================================
COLON "tar.seek", TARDOTSEEK
.word XT_TARDOTSCAN, XT_ZEROEQUAL, XT_DOCONDBRANCH, 1f, XT_DROP, XT_ZERO
1: .word XT_EXIT
END TARDOTSEEK

# ================================================================================
# : tar.reg ( h | 0 -- h | 0 )
# ================================================================================
COLON "tar.reg", TARDOTREG
/*
   skip entries that are not regular files
*/
    # begin dup if dup tar.regular? 0= else false then while
1:  .word XT_DUP, XT_DOCONDBRANCH, 2f, XT_DUP, XT_TARDOTREGULARQ, XT_ZEROEQUAL, XT_DOBRANCH, 3f
2:  .word XT_FALSE
3:  .word XT_DOCONDBRANCH, 4f
      # tar.after tar.seek
      .word XT_TARDOTAFTER, XT_TARDOTSEEK
    # repeat ;
    .word XT_DOBRANCH, 1b
4:  .word XT_EXIT
END TARDOTREG

# ================================================================================
# : tar.valid? ( -- f )
# ================================================================================
COLON "tar.valid?", TARDOTVALIDQ
    # fs.end fs.start - tar.blk < if false exit then
    .word XT_FS_END, XT_FS_START, XT_MINUS, XT_TARDOTBLK, XT_LESS, XT_DOCONDBRANCH, 1f, XT_FALSE, XT_FINISH
1: 
    # fs.start tar.header? ;
    .word XT_FS_START, XT_TARDOTHEADERQ, XT_EXIT
END TARDOTVALIDQ

# ================================================================================
# : tar.first ( -- h | 0 ) fs.start tar.seek tar.reg ;
# ================================================================================
COLON "tar.first", TARDOTFIRST
.word XT_FS_START, XT_TARDOTSEEK, XT_TARDOTREG, XT_EXIT
END TARDOTFIRST
# ================================================================================
# : tar.next ( h -- h' | 0 ) tar.after tar.seek tar.reg ;
# ================================================================================
COLON "tar.next", TARDOTNEXT
.word XT_TARDOTAFTER, XT_TARDOTSEEK, XT_TARDOTREG, XT_EXIT
END TARDOTNEXT

# ================================================================================
# : tar.name ( h -- c-addr u )
# ================================================================================
COLON "tar.name", TARDOTNAME
    # #100 0 ?do dup i + c@ 0= if i unloop exit then loop #100 ;
    .word XT_DOLITERAL, 0x64, XT_ZERO, XT_QDOCHECK, XT_DOCONDBRANCH, 1f, XT_DODO
2:  .word XT_DUP, XT_I, XT_PLUS, XT_CFETCH, XT_ZEROEQUAL, XT_DOCONDBRANCH, 3f, XT_I, XT_UNLOOP, XT_FINISH
3:  .word XT_DOLOOP, 2b
1:  .word XT_DOLITERAL, 0x64, XT_EXIT
END TARDOTNAME

# ================================================================================
# : tar.data ( h -- addr len ) dup tar.blk + swap tar.size ;
# ================================================================================
COLON "tar.data", TARDOTDATA
.word XT_DUP, XT_TARDOTBLK, XT_PLUS, XT_SWAP, XT_TARDOTSIZE, XT_EXIT
END TARDOTDATA

# ================================================================================
# : tar.end ( -- addr ) fs.start begin tar.scan while tar.after repeat ;
# ================================================================================
COLON "tar.end", TARDOTEND
/*
   where the next entry goes
*/
.word XT_FS_START
1: .word XT_TARDOTSCAN, XT_DOCONDBRANCH, 2f, XT_TARDOTAFTER, XT_DOBRANCH, 1b
2: .word XT_EXIT
END TARDOTEND

# ================================================================================
# : tar.free ( -- u ) fs.end tar.end - tar.blk - #-512 and 0 max ;
# ================================================================================
COLON "tar.free", TARDOTFREE
.word XT_FS_END, XT_TARDOTEND, XT_MINUS, XT_TARDOTBLK, XT_MINUS, XT_DOLITERAL, 0xFFFFFE00, XT_AND, XT_ZERO, XT_MAX, XT_EXIT
END TARDOTFREE

# ================================================================================
# : tar.format ( -- )
#    0 tar.shdr !
#    fs.end fs.start ?do i flash.erase flash.page +loop ;
# ================================================================================
COLON "tar.format", TARDOTFORMAT
/*
   empty the area; an append left open (interrupted transfer) is dropped
*/
.word XT_ZERO, XT_TARDOTSHDR, XT_STORE
.word XT_FS_END, XT_FS_START, XT_QDOCHECK, XT_DOCONDBRANCH, 1f, XT_DODO
2: .word XT_I, XT_FLASH_ERASE, XT_FLASH_PAGE, XT_DOPLUSLOOP, 2b
1: .word XT_EXIT
END TARDOTFORMAT

# ================================================================================
# : tar.erased? ( addr len -- f )
# ================================================================================
COLON "tar.erased?", TARDOTERASEDQ
/*
   all len bytes at addr are erased
*/
    # bounds ?do i c@ fs.erased <> if false unloop exit then loop true ;
    .word XT_BOUNDS, XT_QDOCHECK, XT_DOCONDBRANCH, 1f, XT_DODO
2:  .word XT_I, XT_CFETCH, XT_FSDOTERASED, XT_NOTEQUAL, XT_DOCONDBRANCH, 3f, XT_FALSE, XT_UNLOOP, XT_FINISH
3:  .word XT_DOLOOP, 2b
1:  .word XT_TRUE, XT_EXIT
END TARDOTERASEDQ

# ================================================================================
# : tar.bad? ( -- addr | 0 ) tar.bad @ ;
# ================================================================================
COLON "tar.bad?", TARDOTBADQ
.word XT_TARDOTBAD, XT_FETCH, XT_EXIT
END TARDOTBADQ

# ================================================================================
# : tar.check ( -- )
# ================================================================================
COLON "tar.check", TARDOTCHECK
/*
   report: number of entries, how the walk ended, whether free space is erased
*/
    # 0 fs.start begin tar.scan while swap 1+ swap tar.after repeat   ( n end )
    .word XT_ZERO, XT_FS_START
1:  .word XT_TARDOTSCAN, XT_DOCONDBRANCH, 2f, XT_SWAP, XT_1PLUS, XT_SWAP, XT_TARDOTAFTER, XT_DOBRANCH, 1b
2: 
    # swap . ." entries, "
    .word XT_SWAP, XT_DOT
    STRING "entries, "
    .word XT_TYPE
    # tar.bad @ ?dup if
    .word XT_TARDOTBAD, XT_FETCH, XT_QDUP, XT_DOCONDBRANCH, 3f
      # ." damaged block at " hex. drop
      STRING "damaged block at "
      .word XT_TYPE, XT_HEXDOT, XT_DROP
    # else
    .word XT_DOBRANCH, 4f
3: 
      # ." end at " dup hex. ." (free space "
      STRING "end at "
      .word XT_TYPE, XT_DUP, XT_HEXDOT
      STRING "(free space "
      .word XT_TYPE
      # fs.end over - tar.erased? 0= if ." NOT " then ." erased)"
      .word XT_FS_END, XT_OVER, XT_MINUS, XT_TARDOTERASEDQ, XT_ZEROEQUAL, XT_DOCONDBRANCH, 5f
      STRING "NOT "
      .word XT_TYPE
5: 
      STRING "erased)"
      .word XT_TYPE
    # then cr ;
4:  .word XT_CR, XT_EXIT
END TARDOTCHECK

# ================================================================================
# #128 nvariable tar.hbuf                  \ 512 bytes of RAM (snag 19)
# ================================================================================
NVARIABLE "tar.hbuf", TARDOTHBUF, 128
/*
   writing a header
*/
END TARDOTHBUF

# ================================================================================
# : tar.!oct ( n c-addr u -- )
# ================================================================================
COLON "tar.!oct", TARDOTBANGOCT
/*
   n as u-1 octal digits, zero padded, then NUL
*/
    # 1- 2dup + 0 swap c!
    .word XT_1MINUS, XT_2DUP, XT_PLUS, XT_ZERO, XT_SWAP, XT_CSTORE
    # begin dup while
1:  .word XT_DUP, XT_DOCONDBRANCH, 2f
      # 1- 2dup + >r rot dup #7 and [char] 0 + r> c! #3 rshift -rot
      .word XT_1MINUS, XT_2DUP, XT_PLUS, XT_TO_R, XT_ROT, XT_DUP, XT_DOLITERAL, 0x7, XT_AND, XT_DOLITERAL, 0x30, XT_PLUS, XT_R_FROM, XT_CSTORE, XT_DOLITERAL, 0x3, XT_RSHIFT, XT_MROT
    # repeat
    .word XT_DOBRANCH, 1b
2: 
    # 2drop drop ;
    .word XT_2DROP, XT_DROP, XT_EXIT
END TARDOTBANGOCT

# ================================================================================
# : tar.mkhdr ( len c-addr u -- )
# ================================================================================
COLON "tar.mkhdr", TARDOTMKHDR
/*
   ustar header in tar.hbuf for a regular file of len bytes
*/
    # tar.hbuf #512 0 fill
    .word XT_TARDOTHBUF, XT_DOLITERAL, 0x200, XT_ZERO, XT_FILL
    # tar.hbuf swap move
    .word XT_TARDOTHBUF, XT_SWAP, XT_MOVE
    # tar.hbuf #124 + #12 tar.!oct                 \ size
    .word XT_TARDOTHBUF, XT_DOLITERAL, 0x7C, XT_PLUS, XT_DOLITERAL, 0xC, XT_TARDOTBANGOCT
    # #420 tar.hbuf #100 + #8 tar.!oct              \ mode 0644
    .word XT_DOLITERAL, 0x1A4, XT_TARDOTHBUF, XT_DOLITERAL, 0x64, XT_PLUS, XT_DOLITERAL, 0x8, XT_TARDOTBANGOCT
    # 0 tar.hbuf #108 + #8 tar.!oct                \ uid
    .word XT_ZERO, XT_TARDOTHBUF, XT_DOLITERAL, 0x6C, XT_PLUS, XT_DOLITERAL, 0x8, XT_TARDOTBANGOCT
    # 0 tar.hbuf #116 + #8 tar.!oct                \ gid
    .word XT_ZERO, XT_TARDOTHBUF, XT_DOLITERAL, 0x74, XT_PLUS, XT_DOLITERAL, 0x8, XT_TARDOTBANGOCT
    # 0 tar.hbuf #136 + #12 tar.!oct               \ mtime
    .word XT_ZERO, XT_TARDOTHBUF, XT_DOLITERAL, 0x88, XT_PLUS, XT_DOLITERAL, 0xC, XT_TARDOTBANGOCT
    # [char] 0 tar.hbuf #156 + c!                 \ regular file
    .word XT_DOLITERAL, 0x30, XT_TARDOTHBUF, XT_DOLITERAL, 0x9C, XT_PLUS, XT_CSTORE
    # s" ustar" tar.hbuf #257 + swap move         \ magic, NUL from the fill
    STRING "ustar"
    .word XT_TARDOTHBUF, XT_DOLITERAL, 0x101, XT_PLUS, XT_SWAP, XT_MOVE
    # [char] 0 tar.hbuf #263 + c!  [char] 0 tar.hbuf #264 + c!    \ version 00
    .word XT_DOLITERAL, 0x30, XT_TARDOTHBUF, XT_DOLITERAL, 0x107, XT_PLUS, XT_CSTORE, XT_DOLITERAL, 0x30, XT_TARDOTHBUF, XT_DOLITERAL, 0x108, XT_PLUS, XT_CSTORE
    # s" root" tar.hbuf #265 + swap move          \ uname
    STRING "root"
    .word XT_TARDOTHBUF, XT_DOLITERAL, 0x109, XT_PLUS, XT_SWAP, XT_MOVE
    # s" root" tar.hbuf #297 + swap move          \ gname
    STRING "root"
    .word XT_TARDOTHBUF, XT_DOLITERAL, 0x129, XT_PLUS, XT_SWAP, XT_MOVE
    # tar.hbuf #148 + #8 bl fill                   \ checksum: 6 digits NUL space
    .word XT_TARDOTHBUF, XT_DOLITERAL, 0x94, XT_PLUS, XT_DOLITERAL, 0x8, XT_BL, XT_FILL
    # tar.hbuf #512 tar.bsum tar.hbuf #148 + #7 tar.!oct ;
    .word XT_TARDOTHBUF, XT_DOLITERAL, 0x200, XT_TARDOTBSUM, XT_TARDOTHBUF, XT_DOLITERAL, 0x94, XT_PLUS, XT_DOLITERAL, 0x7, XT_TARDOTBANGOCT, XT_EXIT
END TARDOTMKHDR

# ================================================================================
# variable tar.shdr                          \ header address, 0: none open
# ================================================================================
VARIABLE "tar.shdr", TARDOTSHDR
/*
   streaming append state (tar.open tar.h, tar.close, below; tar.add refuses
   while an append is open)
*/
END TARDOTSHDR
# ================================================================================
# variable tar.sdst                          \ next address to program
# ================================================================================
VARIABLE "tar.sdst", TARDOTSDST
END TARDOTSDST
# ================================================================================
# variable tar.sleft                         \ bytes still to come
# ================================================================================
VARIABLE "tar.sleft", TARDOTSLEFT
END TARDOTSLEFT
# ================================================================================
# #16 nvariable tar.sline                    \ one decoded line, up to 64 bytes
# ================================================================================
NVARIABLE "tar.sline", TARDOTSLINE, 16
END TARDOTSLINE

# ================================================================================
# : tar.add ( addr len c-addr u -- )
# ================================================================================
COLON "tar.add", TARDOTADD
/*
   append a regular file entry; an older entry of the same name is hidden
   The data is written first and the header last: until the header is
   written its block is still erased, so the archive ends there and an
   interrupted write leaves it as it was (the new entry just isn't there).
*/
    # tar.shdr @ abort" fs: append open"
    .word XT_TARDOTSHDR, XT_FETCH
    STRING "fs: append open"
    .word XT_QABORT
    # dup 1 #100 within 0= abort" fs: name length not 1..99"
    .word XT_DUP, XT_ONE, XT_DOLITERAL, 0x64, XT_WITHIN, XT_ZEROEQUAL
    STRING "fs: name length not 1..99"
    .word XT_QABORT
    # 2 pick tar.free u> abort" fs: no room"
    .word XT_TWO, XT_PICK, XT_TARDOTFREE, XT_UGREATER
    STRING "fs: no room"
    .word XT_QABORT
    # 2 pick -rot tar.mkhdr                      ( addr len )
    .word XT_TWO, XT_PICK, XT_MROT, XT_TARDOTMKHDR
    # tar.end                                    ( addr len h )
    .word XT_TARDOTEND
    # dup 2 pick tar.round tar.blk + tar.erased? 0= abort" fs: area not erased at end"
    .word XT_DUP, XT_TWO, XT_PICK, XT_TARDOTROUND, XT_TARDOTBLK, XT_PLUS, XT_TARDOTERASEDQ, XT_ZEROEQUAL
    STRING "fs: area not erased at end"
    .word XT_QABORT
    # >r r@ tar.blk + swap fs.program            \ data
    .word XT_TO_R, XT_R_FETCH, XT_TARDOTBLK, XT_PLUS, XT_SWAP, XT_FSDOTPROGRAM
    # tar.hbuf r> tar.blk fs.program ;           \ header last
    .word XT_TARDOTHBUF, XT_R_FROM, XT_TARDOTBLK, XT_FSDOTPROGRAM, XT_EXIT
END TARDOTADD

# ---------------------------------------------------------------------
# streaming append, for files sent over the console (#fsappend):
# len s" name" tar.open   then   tar.h, <hex>   per line   then   tar.close
# Each line is programmed at once (fs.program): every line but the last
# carries whole cells. As in tar.add the header is programmed last, so an
# interrupted append leaves the archive as it was; tar.recover then covers
# the programmed blocks so that appending can go on. Do not use fs.add
# while an append is open (both use tar.hbuf and the archive end).
# 

# ================================================================================
# : tar.hex ( c -- n )
# ================================================================================
COLON "tar.hex", TARDOTHEX
/*
   value of the hex digit c; throws on anything else
*/
    # base @ >r hex digit? r> base ! 0= abort" fs: bad hex digit" ;
    .word XT_BASE, XT_FETCH, XT_TO_R, XT_HEX, XT_DIGITQ, XT_R_FROM, XT_BASE, XT_STORE, XT_ZEROEQUAL
    STRING "fs: bad hex digit"
    .word XT_QABORT, XT_EXIT
END TARDOTHEX

# ================================================================================
# : tar.open ( len c-addr u -- )
# ================================================================================
COLON "tar.open", TARDOTOPEN
/*
   start an entry of len bytes; the data follows with tar.h,
*/
    # tar.shdr @ abort" fs: append already open"
    .word XT_TARDOTSHDR, XT_FETCH
    STRING "fs: append already open"
    .word XT_QABORT
    # dup 1 #100 within 0= abort" fs: name length not 1..99"
    .word XT_DUP, XT_ONE, XT_DOLITERAL, 0x64, XT_WITHIN, XT_ZEROEQUAL
    STRING "fs: name length not 1..99"
    .word XT_QABORT
    # 2 pick tar.free u> abort" fs: no room"
    .word XT_TWO, XT_PICK, XT_TARDOTFREE, XT_UGREATER
    STRING "fs: no room"
    .word XT_QABORT
    # 2 pick -rot tar.mkhdr                      ( len )
    .word XT_TWO, XT_PICK, XT_MROT, XT_TARDOTMKHDR
    # tar.end                                    ( len h )
    .word XT_TARDOTEND
    # dup 2 pick tar.round tar.blk + tar.erased? 0= abort" fs: area not erased at end"
    .word XT_DUP, XT_TWO, XT_PICK, XT_TARDOTROUND, XT_TARDOTBLK, XT_PLUS, XT_TARDOTERASEDQ, XT_ZEROEQUAL
    STRING "fs: area not erased at end"
    .word XT_QABORT
    # dup tar.blk + tar.sdst ! tar.shdr ! tar.sleft ! ;
    .word XT_DUP, XT_TARDOTBLK, XT_PLUS, XT_TARDOTSDST, XT_STORE, XT_TARDOTSHDR, XT_STORE, XT_TARDOTSLEFT, XT_STORE, XT_EXIT
END TARDOTOPEN

# ================================================================================
# : tar.h, ( "hex" -- )
# ================================================================================
COLON "tar.h,", TARDOTHCOMMA
/*
   the next bytes of the entry, as one word of hex digits (2 per byte)
*/
    # tar.shdr @ 0= abort" fs: no append open"
    .word XT_TARDOTSHDR, XT_FETCH, XT_ZEROEQUAL
    STRING "fs: no append open"
    .word XT_QABORT
    # parse-name dup 1 and abort" fs: odd number of hex digits"
    .word XT_PARSENAME, XT_DUP, XT_ONE, XT_AND
    STRING "fs: odd number of hex digits"
    .word XT_QABORT
    # 2/ dup tar.sleft @ u> abort" fs: more data than announced"
    .word XT_2SLASH, XT_DUP, XT_TARDOTSLEFT, XT_FETCH, XT_UGREATER
    STRING "fs: more data than announced"
    .word XT_QABORT
    # dup #64 u> abort" fs: line over 64 bytes"
    .word XT_DUP, XT_DOLITERAL, 0x40, XT_UGREATER
    STRING "fs: line over 64 bytes"
    .word XT_QABORT
    # dup cell 1- and over tar.sleft @ <> and abort" fs: not whole cells"
    .word XT_DUP, XT_CELL, XT_1MINUS, XT_AND, XT_OVER, XT_TARDOTSLEFT, XT_FETCH, XT_NOTEQUAL, XT_AND
    STRING "fs: not whole cells"
    .word XT_QABORT
    # dup >r 0 ?do                               ( c-addr )
    .word XT_DUP, XT_TO_R, XT_ZERO, XT_QDOCHECK, XT_DOCONDBRANCH, 1f, XT_DODO
2: 
      # dup i 2* + c@ tar.hex #4 lshift
      .word XT_DUP, XT_I, XT_2STAR, XT_PLUS, XT_CFETCH, XT_TARDOTHEX, XT_DOLITERAL, 0x4, XT_LSHIFT
      # over i 2* + 1+ c@ tar.hex or
      .word XT_OVER, XT_I, XT_2STAR, XT_PLUS, XT_1PLUS, XT_CFETCH, XT_TARDOTHEX, XT_OR
      # tar.sline i + c!
      .word XT_TARDOTSLINE, XT_I, XT_PLUS, XT_CSTORE
    # loop drop r>                               ( n )
    .word XT_DOLOOP, 2b
1:  .word XT_DROP, XT_R_FROM
    # tar.sline tar.sdst @ 2 pick fs.program
    .word XT_TARDOTSLINE, XT_TARDOTSDST, XT_FETCH, XT_TWO, XT_PICK, XT_FSDOTPROGRAM
    # dup tar.sdst +! negate tar.sleft +! ;
    .word XT_DUP, XT_TARDOTSDST, XT_PLUSSTORE, XT_NEGATE, XT_TARDOTSLEFT, XT_PLUSSTORE, XT_EXIT
END TARDOTHCOMMA

# ================================================================================
# : tar.close ( -- )
# ================================================================================
COLON "tar.close", TARDOTCLOSE
/*
   end the entry: all data there, then the header
*/
    # tar.shdr @ 0= abort" fs: no append open"
    .word XT_TARDOTSHDR, XT_FETCH, XT_ZEROEQUAL
    STRING "fs: no append open"
    .word XT_QABORT
    # tar.sleft @ abort" fs: data missing"
    .word XT_TARDOTSLEFT, XT_FETCH
    STRING "fs: data missing"
    .word XT_QABORT
    # tar.hbuf tar.shdr @ tar.blk fs.program
    .word XT_TARDOTHBUF, XT_TARDOTSHDR, XT_FETCH, XT_TARDOTBLK, XT_FSDOTPROGRAM
    # 0 tar.shdr ! ;
    .word XT_ZERO, XT_TARDOTSHDR, XT_STORE, XT_EXIT
END TARDOTCLOSE

# ================================================================================
# : tar.recover ( -- )
# ================================================================================
COLON "tar.recover", TARDOTRECOVER
/*
   after an interrupted append (or a reboot during one): a hidden entry
   .partial over the programmed blocks after the archive end, so the free
   space is erased again; nothing if nothing was programmed
*/
    # 0 tar.shdr !
    .word XT_ZERO, XT_TARDOTSHDR, XT_STORE
    # tar.end dup tar.blk tar.erased? 0= abort" fs: end block not erased"
    .word XT_TARDOTEND, XT_DUP, XT_TARDOTBLK, XT_TARDOTERASEDQ, XT_ZEROEQUAL
    STRING "fs: end block not erased"
    .word XT_QABORT
    # dup tar.blk + fs.end                       ( h start a )
    .word XT_DUP, XT_TARDOTBLK, XT_PLUS, XT_FS_END
    # begin 2dup u< while
1:  .word XT_2DUP, XT_ULESS, XT_DOCONDBRANCH, 2f
      # 1- dup c@ fs.erased <> if               \ last programmed byte
      .word XT_1MINUS, XT_DUP, XT_CFETCH, XT_FSDOTERASED, XT_NOTEQUAL, XT_DOCONDBRANCH, 3f
         # 1+ over - nip                        ( h len )
         .word XT_1PLUS, XT_OVER, XT_MINUS, XT_NIP
         # s" .partial" tar.mkhdr
         STRING ".partial"
         .word XT_TARDOTMKHDR
         # tar.hbuf swap tar.blk fs.program exit
         .word XT_TARDOTHBUF, XT_SWAP, XT_TARDOTBLK, XT_FSDOTPROGRAM, XT_FINISH
      # then
3:  # repeat
    .word XT_DOBRANCH, 1b
2: 
    # 2drop drop ;
    .word XT_2DROP, XT_DROP, XT_EXIT
END TARDOTRECOVER

# ================================================================================
# : fs.use-tar ( -- )
# ================================================================================
COLON "fs.use-tar", FSDOTUSEMINUSTAR
    # ['] tar.valid? is fs.valid?
    .word XT_DOXLITERAL, XT_TARDOTVALIDQ, XT_DOXLITERAL, XT_FSDOTVALIDQ, XT_DEFER_STORE
    # ['] tar.first  is fs.first
    .word XT_DOXLITERAL, XT_TARDOTFIRST, XT_DOXLITERAL, XT_FSDOTFIRST, XT_DEFER_STORE
    # ['] tar.next   is fs.next
    .word XT_DOXLITERAL, XT_TARDOTNEXT, XT_DOXLITERAL, XT_FSDOTNEXT, XT_DEFER_STORE
    # ['] tar.name   is fs.name
    .word XT_DOXLITERAL, XT_TARDOTNAME, XT_DOXLITERAL, XT_FSDOTNAME, XT_DEFER_STORE
    # ['] tar.data   is fs.data
    .word XT_DOXLITERAL, XT_TARDOTDATA, XT_DOXLITERAL, XT_FSDOTDATA, XT_DEFER_STORE
    # ['] tar.add    is fs.add
    .word XT_DOXLITERAL, XT_TARDOTADD, XT_DOXLITERAL, XT_FSDOTADD, XT_DEFER_STORE
    # ['] tar.format is fs.format
    .word XT_DOXLITERAL, XT_TARDOTFORMAT, XT_DOXLITERAL, XT_FSDOTFORMAT, XT_DEFER_STORE
    # ['] tar.free   is fs.free
    .word XT_DOXLITERAL, XT_TARDOTFREE, XT_DOXLITERAL, XT_FSDOTFREE, XT_DEFER_STORE
    # ['] tar.bad?   is fs.bad
    .word XT_DOXLITERAL, XT_TARDOTBADQ, XT_DOXLITERAL, XT_FSDOTBAD, XT_DEFER_STORE
    # ['] tar.check  is fs.check
    .word XT_DOXLITERAL, XT_TARDOTCHECK, XT_DOXLITERAL, XT_FSDOTCHECK, XT_DEFER_STORE
    # ['] fs.list    is fs.dir ;
    .word XT_DOXLITERAL, XT_FSDOTLIST, XT_DOXLITERAL, XT_FSDOTDIR, XT_DEFER_STORE, XT_EXIT
END FSDOTUSEMINUSTAR
