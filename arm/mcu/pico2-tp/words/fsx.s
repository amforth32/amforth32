# transpiling lib/fsx.frt on 2026/12/19 21:05:21

# fsx.frt: step 3 of 3 (fsx-base, fsx-fat, fsx): the format hooks, each an
# xdefer whose default is the FAT word already loaded (fsx-fat.frt), so the
# hooks work at once and the transpiler writes each default into its DEFER
# (no hand edit). Then the generic words of lib/fs.frt (fs.same? to the
# end, unchanged), then fs.use-fat and fs.use-boot from lib/fs-fat.frt.

# ================================================================================
# ' fat.valid? xdefer fs.valid? ( -- f )            \ area holds a valid archive
# ================================================================================
DEFER "fs.valid?", FSDOTVALIDQ, XT_FATDOTVALIDQ /* ( -- f ) area holds a valid archive */
/*
   ---------------------------------------------------------------------
   format hooks, FAT by default
*/
END FSDOTVALIDQ
# ================================================================================
# ' fat.first xdefer fs.first ( -- h | 0 )          \ first file entry
# ================================================================================
DEFER "fs.first", FSDOTFIRST, XT_FATDOTFIRST /* ( -- h | 0 ) first file entry */
END FSDOTFIRST
# ================================================================================
# ' fat.next xdefer fs.next ( h -- h' | 0 )         \ next file entry
# ================================================================================
DEFER "fs.next", FSDOTNEXT, XT_FATDOTNEXT /* ( h -- h' | 0 ) next file entry */
END FSDOTNEXT
# ================================================================================
# ' fat.name xdefer fs.name ( h -- c-addr u )       \ name of an entry
# ================================================================================
DEFER "fs.name", FSDOTNAME, XT_FATDOTNAME /* ( h -- c-addr u ) name of an entry */
END FSDOTNAME
# ================================================================================
# ' fat.data xdefer fs.data ( h -- addr len )       \ data of an entry, in place
# ================================================================================
DEFER "fs.data", FSDOTDATA, XT_FATDOTDATA /* ( h -- addr len ) data of an entry, in place */
END FSDOTDATA
# ======================================================================================
# ' fat.add xdefer fs.add ( addr len c-addr u -- )  \ add file c-addr u holding addr len
# ======================================================================================
DEFER "fs.add", FSDOTADD, XT_FATDOTADD /* ( addr len c-addr u -- ) add file c-addr u holding addr len */
END FSDOTADD
# ================================================================================
# ' fat.format xdefer fs.format ( -- )              \ empty the area
# ================================================================================
DEFER "fs.format", FSDOTFORMAT, XT_FATDOTFORMAT /* ( -- ) empty the area */
END FSDOTFORMAT
# ======================================================================================
# ' fat.free xdefer fs.free ( -- u )                \ largest file fs.add can still take
# ======================================================================================
DEFER "fs.free", FSDOTFREE, XT_FATDOTFREE /* ( -- u ) largest file fs.add can still take */
END FSDOTFREE
# ========================================================================================
# ' fat.bad? xdefer fs.bad ( -- addr | 0 )          \ damaged block of the last walk, or 0
# ========================================================================================
DEFER "fs.bad", FSDOTBAD, XT_FATDOTBADQ /* ( -- addr | 0 ) damaged block of the last walk, or 0 */
END FSDOTBAD
# ================================================================================
# ' fat.check xdefer fs.check ( -- )                \ report on the area
# ================================================================================
DEFER "fs.check", FSDOTCHECK, XT_FATDOTCHECK /* ( -- ) report on the area */
END FSDOTCHECK
# ================================================================================
# ' fat.dir xdefer fs.dir ( -- )                    \ list the files
# ================================================================================
DEFER "fs.dir", FSDOTDIR, XT_FATDOTDIR /* ( -- ) list the files */
END FSDOTDIR
# ====================================================================================
# ' fat.open xdefer fs.open ( len c-addr u -- )     \ start file c-addr u of len bytes
# ====================================================================================
DEFER "fs.open", FSDOTOPEN, XT_FATDOTOPEN /* ( len c-addr u -- ) start file c-addr u of len bytes */
END FSDOTOPEN
# ================================================================================
# ' fat.h, xdefer fs.h, ( "hex" -- )                \ its next bytes, hex digits
# ================================================================================
DEFER "fs.h,", FSDOTHCOMMA, XT_FATDOTHCOMMA /* ( "hex" -- ) its next bytes, hex digits */
END FSDOTHCOMMA
# ================================================================================
# ' fat.close xdefer fs.close ( -- )                \ end it: all data there
# ================================================================================
DEFER "fs.close", FSDOTCLOSE, XT_FATDOTCLOSE /* ( -- ) end it: all data there */
END FSDOTCLOSE
# ================================================================================
# ' fat.recover xdefer fs.recover ( -- )
# ================================================================================
DEFER "fs.recover", FSDOTRECOVER, XT_FATDOTRECOVER /* ( -- ) */
/*
   after a failed or cut fs.open .. fs.close
*/
END FSDOTRECOVER

# ---------------------------------------------------------------------
# generic words

# ================================================================================
# : fs.same? ( c-addr u h -- f ) fs.name compare 0= ;
# ================================================================================
COLON "fs.same?", FSDOTSAMEQ /* ( c-addr u h -- f ) */
.word XT_FSDOTNAME, XT_COMPARE, XT_ZEROEQUAL, XT_EXIT
END FSDOTSAMEQ
# ================================================================================
# : fs.gone? ( c-addr u h -- f ) fs.name fs.wh? ;
# ================================================================================
COLON "fs.gone?", FSDOTGONEQ /* ( c-addr u h -- f ) */
.word XT_FSDOTNAME, XT_FSDOTWHQ, XT_EXIT
END FSDOTGONEQ

# ================================================================================
# : fs.find ( c-addr u -- h | 0 )
# ================================================================================
COLON "fs.find", FSDOTFIND /* ( c-addr u -- h | 0 ) */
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
COLON "fs.file?", FSDOTFILEQ /* ( c-addr u -- addr len true | false ) */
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
COLON "fs.file", FSDOTFILE /* ( "name" -- addr len ) */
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
COLON "fs.printable", FSDOTPRINTABLE /* ( c -- c' ) */
/*
   c, or '.' if c is a control byte other than TAB, or above $7E
*/
.word XT_DUP, XT_DOLITERAL, 0x9, XT_EQUAL, XT_DOCONDBRANCH, 1f, XT_FINISH
1: .word XT_QASCII, XT_EXIT
END FSDOTPRINTABLE

# ================================================================================
# : fs.type ( addr len -- )
# ================================================================================
COLON "fs.type", FSDOTTYPE /* ( addr len -- ) */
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
COLON "fs.cated", FSDOTCATED /* ( c-addr u -- ) */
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
COLON "fs.cat", FSDOTCAT /* ( "name" -- ) */
/*
   parsing form of fs.cated
*/
.word XT_PARSENAME, XT_FSDOTCATED, XT_EXIT
END FSDOTCAT

# ================================================================================
# : fs.dumped ( c-addr u -- )
# ================================================================================
COLON "fs.dumped", FSDOTDUMPED /* ( c-addr u -- ) */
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
COLON "fs.dump", FSDOTDUMP /* ( "name" -- ) */
/*
   parsing form of fs.dumped
*/
.word XT_PARSENAME, XT_FSDOTDUMPED, XT_EXIT
END FSDOTDUMP

# ================================================================================
# : fs.live? ( h -- f ) dup fs.name fs.find = ;
# ================================================================================
COLON "fs.live?", FSDOTLIVEQ /* ( h -- f ) */
/*
   entry h is the current copy of its file
*/
.word XT_DUP, XT_FSDOTNAME, XT_FSDOTFIND, XT_EQUAL, XT_EXIT
END FSDOTLIVEQ

# ================================================================================
# : fs.list ( -- )
# ================================================================================
COLON "fs.list", FSDOTLIST /* ( -- ) */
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
COLON "fs.delete", FSDOTDELETE /* ( c-addr u -- ) */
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
COLON "fs.source", FSDOTSOURCE /* ( -- addr u ) */
.word XT_FSDOTILINE, XT_FETCH, XT_FSDOTILEN, XT_FETCH, XT_EXIT
END FSDOTSOURCE

# ================================================================================
# : fs.refill ( -- f )
# ================================================================================
COLON "fs.refill", FSDOTREFILL /* ( -- f ) */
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
COLON "fs.lines", FSDOTLINES /* ( -- ) */
1: .word XT_REFILL, XT_DOCONDBRANCH, 2f, XT_INTERPRET, XT_DOBRANCH, 1b
2: .word XT_EXIT
END FSDOTLINES

# ================================================================================
# : fs.where ( -- )
# ================================================================================
COLON "fs.where", FSDOTWHERE /* ( -- ) */
    # ."  in " fs.iname @ fs.inamelen @ type ."  line " fs.inum @ u. ;
    STRING " in "
    .word XT_TYPE, XT_FSDOTINAME, XT_FETCH, XT_FSDOTINAMELEN, XT_FETCH, XT_TYPE
    STRING " line "
    .word XT_TYPE, XT_FSDOTINUM, XT_FETCH, XT_UDOT, XT_EXIT
END FSDOTWHERE

# ================================================================================
# : fs.included ( i*x c-addr u -- j*x )
# ================================================================================
COLON "fs.included", FSDOTINCLUDED /* ( i*x c-addr u -- j*x ) */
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
COLON "fs.include", FSDOTINCLUDE /* ( i*x "name" -- j*x ) */
/*
   parsing form of fs.included
*/
.word XT_PARSENAME, XT_FSDOTINCLUDED, XT_EXIT
END FSDOTINCLUDE

# ---------------------------------------------------------------------
# back to the FAT after another backend, and the boot (from lib/fs-fat.frt)

# ================================================================================
# : fs.use-fat ( -- )               \ the fs words on the FAT alone
# ================================================================================
COLON "fs.use-fat", FSDOTUSEMINUSFAT /* ( -- ) the fs words on the FAT alone */
    # fat.mend
    .word XT_FATDOTMEND
    # ['] fat.dir is fs.dir
    .word XT_DOXLITERAL, XT_FATDOTDIR, XT_DOXLITERAL, XT_FSDOTDIR, XT_DEFER_STORE
    # ['] fat.valid? is fs.valid?
    .word XT_DOXLITERAL, XT_FATDOTVALIDQ, XT_DOXLITERAL, XT_FSDOTVALIDQ, XT_DEFER_STORE
    # ['] fat.first is fs.first
    .word XT_DOXLITERAL, XT_FATDOTFIRST, XT_DOXLITERAL, XT_FSDOTFIRST, XT_DEFER_STORE
    # ['] fat.next is fs.next
    .word XT_DOXLITERAL, XT_FATDOTNEXT, XT_DOXLITERAL, XT_FSDOTNEXT, XT_DEFER_STORE
    # ['] fat.name is fs.name
    .word XT_DOXLITERAL, XT_FATDOTNAME, XT_DOXLITERAL, XT_FSDOTNAME, XT_DEFER_STORE
    # ['] fat.data is fs.data
    .word XT_DOXLITERAL, XT_FATDOTDATA, XT_DOXLITERAL, XT_FSDOTDATA, XT_DEFER_STORE
    # ['] fat.add is fs.add
    .word XT_DOXLITERAL, XT_FATDOTADD, XT_DOXLITERAL, XT_FSDOTADD, XT_DEFER_STORE
    # ['] fat.format is fs.format
    .word XT_DOXLITERAL, XT_FATDOTFORMAT, XT_DOXLITERAL, XT_FSDOTFORMAT, XT_DEFER_STORE
    # ['] fat.free is fs.free
    .word XT_DOXLITERAL, XT_FATDOTFREE, XT_DOXLITERAL, XT_FSDOTFREE, XT_DEFER_STORE
    # ['] fat.bad? is fs.bad
    .word XT_DOXLITERAL, XT_FATDOTBADQ, XT_DOXLITERAL, XT_FSDOTBAD, XT_DEFER_STORE
    # ['] fat.check is fs.check
    .word XT_DOXLITERAL, XT_FATDOTCHECK, XT_DOXLITERAL, XT_FSDOTCHECK, XT_DEFER_STORE
    # ['] fat.open is fs.open
    .word XT_DOXLITERAL, XT_FATDOTOPEN, XT_DOXLITERAL, XT_FSDOTOPEN, XT_DEFER_STORE
    # ['] fat.h, is fs.h,
    .word XT_DOXLITERAL, XT_FATDOTHCOMMA, XT_DOXLITERAL, XT_FSDOTHCOMMA, XT_DEFER_STORE
    # ['] fat.close is fs.close
    .word XT_DOXLITERAL, XT_FATDOTCLOSE, XT_DOXLITERAL, XT_FSDOTCLOSE, XT_DEFER_STORE
    # ['] fat.recover is fs.recover ;
    .word XT_DOXLITERAL, XT_FATDOTRECOVER, XT_DOXLITERAL, XT_FSDOTRECOVER, XT_DEFER_STORE, XT_EXIT
END FSDOTUSEMINUSFAT

# ================================================================================
# : fs.use-boot ( -- )
# ================================================================================
COLON "fs.use-boot", FSDOTUSEMINUSBOOT /* ( -- ) */
    # fat.mend fs.use-fat ;
    .word XT_FATDOTMEND, XT_FSDOTUSEMINUSFAT, XT_EXIT
END FSDOTUSEMINUSBOOT
