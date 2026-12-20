# transpiling lib/fs-fat.frt on 2026/12/16 12:59:05
# Hand edits after transpiling (redo them after any new transpile; the
# transpiler wrote none of these):
# - the eight buffer: words: VARIABLE -> NVARIABLE with the cell count
#   (snag.md 19 kind: the size was dropped, one cell left):
#   fat.nb 65 (#260 bytes), fat.buf 1024 (flash.page, 4096 bytes),
#   fat.bb 64 (#256), fat.map 256 (fat.mapn, #1024), fat.n83 3 (#11),
#   fat.sb 64 (#256), fat.sname 65 (#260), fat.lb 65 (#260)
# - fat.ok-c?: { and } tested by number ($7B $7D), as the shell drops
#   braces from the source line (snag.md 60); fs-fat.frt not changed yet
# Pico 2 only (fat.start, flash.program): included by rv and arm
# mcu/pico2/dict_mcu.inc after fslib.s, fs-tar.s and fat.s.

# fs-fat.frt: a small FAT beside the tar file system (plan: common/fat.md).
# Needs the file system words of the core (fs.* tar.*) and fat.start /
# fat.end (words/fat.s, FATFLASH in pico2.ld).
# 
# The FAT is a backend under the fs words, through fs.frt's format hooks:
# fs.use-fat points them at the FAT alone, fs.use-tar+fat at tar + FAT
# (writes, and files streamed in with fs.open, go to the FAT), fs.use-tar
# (lib/fs-tar.frt) at the tar alone. fs.use-boot, at power-up (the pico2
# turnkey, before fs.boot): the FAT alone (F9 step 4: make uf2, fs-flash and
# pico2w-fs.frt all fill the FAT). Under tar + FAT a walk goes through the
# tar entries, then the FAT entries; fs.find takes the last match, so a FAT
# file hides a tar file of the same name; fs.dir lists both through fat+dir.
# fat.dir lists the FAT alone (size, date, time, name; names starting with .
# hidden; the files, bytes, bytes free and directory entries free), tar.dir
# the tar.
# 
# The FAT area holds standard FAT12 in sectors of one flash.page (mtools
# reads and writes it: make fs-img / fs-flash / fat-get, make uf2); its size comes
# from fat.start .. fat.end (n sectors; 512K of 4K: n = 128):
# sector 0 boot sector, 1 journal, 2 journal flag (3 reserved sectors),
# 3 the FAT, 4 the root directory (one sector: 128 entries of 32 bytes
# at 4K), 5 .. n-1 clusters 2 .. n-4 (one sector a cluster).
# No subdirectories. Long names (VFAT): read, matched and written, up to
# 255 characters, printable ASCII; the 8.3 alias is not matched. A name
# that fits 8.3 is written as a plain entry; any other gets long-name
# entries and the alias ~nnnnnnn.ext (n: its slot number). A file is used
# only if its clusters are contiguous, so it is an addr len in flash like
# a tar file; files the board writes always are.
# 
# Writing (fat.save, fat.delete; fs.add on the FAT): the data goes to
# a free run of clusters first, then the new directory page is committed:
# copied to the journal, the flag set, the directory page rewritten, the FAT
# rebuilt from the directory (every file is contiguous, so the FAT follows
# from the start clusters and sizes), the flag erased. fat.mend (run by
# fs.use-fat and fs.use-tar+fat) finishes a commit a power cut stopped:
# flag set, the journal to the directory, the FAT rebuilt. So a cut leaves
# the old or the new state. Writing is refused while a file from the PC is
# not contiguous.

# --- layout ---

# ================================================================================
# flash.page constant fat.sec        \ bytes a sector: one flash page
# ================================================================================
CONSTANT "fat.sec", FATDOTSEC, 0x1000
END FATDOTSEC
# ================================================================================
# #32 constant fat.esz               \ bytes a directory entry
# ================================================================================
CONSTANT "fat.esz", FATDOTESZ, 0x20
END FATDOTESZ
# ====================================================================================
# fat.sec fat.esz / constant fat.ents \ root directory entries: the root is one sector
# ====================================================================================
CONSTANT "fat.ents", FATDOTENTS, 0x80
END FATDOTENTS
# ================================================================================
# : fat.n ( -- n ) fat.end fat.start - fat.sec / ;   \ sectors in the area
# ================================================================================
COLON "fat.n", FATDOTN
.word XT_FAT_END, XT_FAT_START, XT_MINUS, XT_FATDOTSEC, XT_SLASH, XT_EXIT
END FATDOTN
# ================================================================================
# : fat.top ( -- c ) fat.n 3 - ;     \ first cluster past the area
# ================================================================================
COLON "fat.top", FATDOTTOP
.word XT_FATDOTN, XT_DOLITERAL, 0x3, XT_MINUS, XT_EXIT
END FATDOTTOP
# =================================================================================
# #1024 constant fat.mapn            \ clusters fat.map can hold (4M of 4K sectors)
# =================================================================================
CONSTANT "fat.mapn", FATDOTMAPN, 0x400
END FATDOTMAPN
# ================================================================================
# : fat.s ( n -- addr ) fat.sec * fat.start + ;   \ sector n of the area
# ================================================================================
COLON "fat.s", FATDOTS
.word XT_FATDOTSEC, XT_STAR, XT_FAT_START, XT_PLUS, XT_EXIT
END FATDOTS
# ================================================================================
# : fat.boot ( -- addr ) 0 fat.s ;
# ================================================================================
COLON "fat.boot", FATDOTBOOT
.word XT_ZERO, XT_FATDOTS, XT_EXIT
END FATDOTBOOT
# ================================================================================
# : fat.fat ( -- addr ) 3 fat.s ;
# ================================================================================
COLON "fat.fat", FATDOTFAT
.word XT_DOLITERAL, 0x3, XT_FATDOTS, XT_EXIT
END FATDOTFAT
# ================================================================================
# : fat.root ( -- addr ) 4 fat.s ;
# ================================================================================
COLON "fat.root", FATDOTROOT
.word XT_FOUR, XT_FATDOTS, XT_EXIT
END FATDOTROOT
# ================================================================================
# : fat.cl ( c -- addr ) 3 + fat.s ;               \ cluster c (2 is sector 5)
# ================================================================================
COLON "fat.cl", FATDOTCL
.word XT_DOLITERAL, 0x3, XT_PLUS, XT_FATDOTS, XT_EXIT
END FATDOTCL

# --- reading the area ---

# ================================================================================
# : fat.w@ ( addr -- u ) dup c@ swap 1+ c@ #8 lshift or ;   \ 16 bits, any address
# ================================================================================
COLON "fat.w@", FATDOTWAT
.word XT_DUP, XT_CFETCH, XT_SWAP, XT_1PLUS, XT_CFETCH, XT_DOLITERAL, 0x8, XT_LSHIFT, XT_OR, XT_EXIT
END FATDOTWAT
# ================================================================================
# : fat.l@ ( addr -- u ) dup fat.w@ swap 2 + fat.w@ #16 lshift or ;
# ================================================================================
COLON "fat.l@", FATDOTLAT
.word XT_DUP, XT_FATDOTWAT, XT_SWAP, XT_TWO, XT_PLUS, XT_FATDOTWAT, XT_DOLITERAL, 0x10, XT_LSHIFT, XT_OR, XT_EXIT
END FATDOTLAT
# ================================================================================
# : fat.valid? ( -- f )             \ the boot sector describes the layout above
# ================================================================================
COLON "fat.valid?", FATDOTVALIDQ /* ( -- f ) the boot sector describes the layout above */
    # fat.boot #11 + fat.w@ fat.sec =
    .word XT_FATDOTBOOT, XT_DOLITERAL, 0xB, XT_PLUS, XT_FATDOTWAT, XT_FATDOTSEC, XT_EQUAL
    # fat.boot #13 + c@ 1 = and
    .word XT_FATDOTBOOT, XT_DOLITERAL, 0xD, XT_PLUS, XT_CFETCH, XT_ONE, XT_EQUAL, XT_AND
    # fat.boot #14 + fat.w@ 3 = and
    .word XT_FATDOTBOOT, XT_DOLITERAL, 0xE, XT_PLUS, XT_FATDOTWAT, XT_DOLITERAL, 0x3, XT_EQUAL, XT_AND
    # fat.boot #16 + c@ 1 = and
    .word XT_FATDOTBOOT, XT_DOLITERAL, 0x10, XT_PLUS, XT_CFETCH, XT_ONE, XT_EQUAL, XT_AND
    # fat.boot #17 + fat.w@ fat.ents = and
    .word XT_FATDOTBOOT, XT_DOLITERAL, 0x11, XT_PLUS, XT_FATDOTWAT, XT_FATDOTENTS, XT_EQUAL, XT_AND
    # fat.boot #19 + fat.w@ fat.n = and
    .word XT_FATDOTBOOT, XT_DOLITERAL, 0x13, XT_PLUS, XT_FATDOTWAT, XT_FATDOTN, XT_EQUAL, XT_AND
    # fat.top fat.mapn > 0= and
    .word XT_FATDOTTOP, XT_FATDOTMAPN, XT_GREATER, XT_ZEROEQUAL, XT_AND
    # fat.boot #22 + fat.w@ 1 = and
    .word XT_FATDOTBOOT, XT_DOLITERAL, 0x16, XT_PLUS, XT_FATDOTWAT, XT_ONE, XT_EQUAL, XT_AND
    # fat.boot #510 + fat.w@ $AA55 = and ;
    .word XT_FATDOTBOOT, XT_DOLITERAL, 0x1FE, XT_PLUS, XT_FATDOTWAT, XT_DOLITERAL, 0xAA55, XT_EQUAL, XT_AND, XT_EXIT
END FATDOTVALIDQ
# ================================================================================
# : fat.ent ( c -- v )              \ FAT12 entry of cluster c
# ================================================================================
COLON "fat.ent", FATDOTENT /* ( c -- v ) FAT12 entry of cluster c */
    # dup dup 2/ + fat.fat + fat.w@ swap 1 and if 4 rshift else $FFF and then ;
    .word XT_DUP, XT_DUP, XT_2SLASH, XT_PLUS, XT_FATDOTFAT, XT_PLUS, XT_FATDOTWAT, XT_SWAP, XT_ONE, XT_AND, XT_DOCONDBRANCH, 1f, XT_FOUR, XT_RSHIFT, XT_DOBRANCH, 2f
1:  .word XT_DOLITERAL, 0xFFF, XT_AND
2:  .word XT_EXIT
END FATDOTENT

# --- directory entries: the handle h is the entry's address ---

# ================================================================================
# : fat.clu ( h -- c ) #26 + fat.w@ ;
# ================================================================================
COLON "fat.clu", FATDOTCLU
.word XT_DOLITERAL, 0x1A, XT_PLUS, XT_FATDOTWAT, XT_EXIT
END FATDOTCLU
# ================================================================================
# : fat.size ( h -- u ) #28 + fat.l@ ;
# ================================================================================
COLON "fat.size", FATDOTSIZE
.word XT_DOLITERAL, 0x1C, XT_PLUS, XT_FATDOTLAT, XT_EXIT
END FATDOTSIZE
# ================================================================================
# : fat.ncl ( u -- n ) fat.sec 1- + fat.sec / ;    \ clusters for u bytes
# ================================================================================
COLON "fat.ncl", FATDOTNCL
.word XT_FATDOTSEC, XT_1MINUS, XT_PLUS, XT_FATDOTSEC, XT_SLASH, XT_EXIT
END FATDOTNCL
# =========================================================================================
# : fat.used? ( h -- f )            \ a file: not free, not a label, directory or long name
# =========================================================================================
COLON "fat.used?", FATDOTUSEDQ /* ( h -- f ) a file: not free, not a label, directory or long name */
    # dup c@ dup 0<> swap $E5 <> and swap #11 + c@ $18 and 0= and ;
    .word XT_DUP, XT_CFETCH, XT_DUP, XT_NOTZEROEQUAL, XT_SWAP, XT_DOLITERAL, 0xE5, XT_NOTEQUAL, XT_AND, XT_SWAP, XT_DOLITERAL, 0xB, XT_PLUS, XT_CFETCH, XT_DOLITERAL, 0x18, XT_AND, XT_ZEROEQUAL, XT_AND, XT_EXIT
END FATDOTUSEDQ
# ================================================================================
# : fat.ok? ( h -- f )              \ its clusters contiguous and in the area
# ================================================================================
COLON "fat.ok?", FATDOTOKQ /* ( h -- f ) its clusters contiguous and in the area */
    # dup fat.size fat.ncl ?dup 0= if fat.clu 0= exit then
    .word XT_DUP, XT_FATDOTSIZE, XT_FATDOTNCL, XT_QDUP, XT_ZEROEQUAL, XT_DOCONDBRANCH, 1f, XT_FATDOTCLU, XT_ZEROEQUAL, XT_FINISH
1: 
    # swap fat.clu
    .word XT_SWAP, XT_FATDOTCLU
    # 2dup + fat.top > if 2drop false exit then
    .word XT_2DUP, XT_PLUS, XT_FATDOTTOP, XT_GREATER, XT_DOCONDBRANCH, 2f, XT_2DROP, XT_FALSE, XT_FINISH
2: 
    # dup 2 < if 2drop false exit then
    .word XT_DUP, XT_TWO, XT_LESS, XT_DOCONDBRANCH, 3f, XT_2DROP, XT_FALSE, XT_FINISH
3: 
    # swap 1- 0 ?do dup fat.ent over 1+ <> if drop false unloop exit then 1+ loop
    .word XT_SWAP, XT_1MINUS, XT_ZERO, XT_QDOCHECK, XT_DOCONDBRANCH, 4f, XT_DODO
5:  .word XT_DUP, XT_FATDOTENT, XT_OVER, XT_1PLUS, XT_NOTEQUAL, XT_DOCONDBRANCH, 6f, XT_DROP, XT_FALSE, XT_UNLOOP, XT_FINISH
6:  .word XT_1PLUS, XT_DOLOOP, 5b
4: 
    # fat.ent $FF8 u< 0= ;
    .word XT_FATDOTENT, XT_DOLITERAL, 0xFF8, XT_ULESS, XT_ZEROEQUAL, XT_EXIT
END FATDOTOKQ
# ================================================================================
# : fat.live? ( h -- f ) dup fat.used? if fat.ok? else drop false then ;
# ================================================================================
COLON "fat.live?", FATDOTLIVEQ
.word XT_DUP, XT_FATDOTUSEDQ, XT_DOCONDBRANCH, 1f, XT_FATDOTOKQ, XT_DOBRANCH, 2f
1: .word XT_DROP, XT_FALSE
2: .word XT_EXIT
END FATDOTLIVEQ
# ================================================================================
# : fat.end? ( h -- f )             \ past the directory, or at its end mark
# ================================================================================
COLON "fat.end?", FATDOTENDQ /* ( h -- f ) past the directory, or at its end mark */
    # dup fat.root fat.sec + u< 0= if drop true exit then c@ 0= ;
    .word XT_DUP, XT_FATDOTROOT, XT_FATDOTSEC, XT_PLUS, XT_ULESS, XT_ZEROEQUAL, XT_DOCONDBRANCH, 1f, XT_DROP, XT_TRUE, XT_FINISH
1:  .word XT_CFETCH, XT_ZEROEQUAL, XT_EXIT
END FATDOTENDQ
# ================================================================================
# : fat.scan ( h -- h | 0 )         \ the first live entry at or after h
# ================================================================================
COLON "fat.scan", FATDOTSCAN /* ( h -- h | 0 ) the first live entry at or after h */
    # begin dup fat.end? if drop 0 exit then dup fat.live? 0= while fat.esz + repeat ;
1:  .word XT_DUP, XT_FATDOTENDQ, XT_DOCONDBRANCH, 2f, XT_DROP, XT_ZERO, XT_FINISH
2:  .word XT_DUP, XT_FATDOTLIVEQ, XT_ZEROEQUAL, XT_DOCONDBRANCH, 3f, XT_FATDOTESZ, XT_PLUS, XT_DOBRANCH, 1b
3:  .word XT_EXIT
END FATDOTSCAN
# ================================================================================
# : fat.first ( -- h | 0 ) fat.valid? 0= if 0 exit then fat.root fat.scan ;
# ================================================================================
COLON "fat.first", FATDOTFIRST
.word XT_FATDOTVALIDQ, XT_ZEROEQUAL, XT_DOCONDBRANCH, 1f, XT_ZERO, XT_FINISH
1: .word XT_FATDOTROOT, XT_FATDOTSCAN, XT_EXIT
END FATDOTFIRST
# ================================================================================
# : fat.next ( h -- h' | 0 ) fat.esz + fat.scan ;
# ================================================================================
COLON "fat.next", FATDOTNEXT
.word XT_FATDOTESZ, XT_PLUS, XT_FATDOTSCAN, XT_EXIT
END FATDOTNEXT
# ================================================================================
# : fat.data ( h -- addr len ) dup fat.clu fat.cl swap fat.size ;
# ================================================================================
COLON "fat.data", FATDOTDATA
.word XT_DUP, XT_FATDOTCLU, XT_FATDOTCL, XT_SWAP, XT_FATDOTSIZE, XT_EXIT
END FATDOTDATA

# ====================================================================================
# #260 buffer: fat.nb                \ fat.name: the name (20 long-name parts at most)
# ====================================================================================
NVARIABLE "fat.nb", FATDOTNB, 65
END FATDOTNB
# ================================================================================
# 0 value fat.nl
# ================================================================================
VALUE "fat.nl", FATDOTNL, 0x0
END FATDOTNL
# ================================================================================
# 0 value fat.lo                     \ fat.part: lower case?
# ================================================================================
VALUE "fat.lo", FATDOTLO, 0x0
END FATDOTLO
# ================================================================================
# : fat.nc ( c -- ) fat.nb fat.nl + c! fat.nl 1+ to fat.nl ;
# ================================================================================
COLON "fat.nc", FATDOTNC
.word XT_FATDOTNB, XT_FATDOTNL, XT_PLUS, XT_CSTORE, XT_FATDOTNL, XT_1PLUS, XT_DOTO, XT_FATDOTNL, XT_EXIT
END FATDOTNC
# ================================================================================
# : fat.part ( addr n lower -- )    \ n characters, spaces dropped
# ================================================================================
COLON "fat.part", FATDOTPART /* ( addr n lower -- ) n characters, spaces dropped */
    # to fat.lo 0 ?do
    .word XT_DOTO, XT_FATDOTLO, XT_ZERO, XT_QDOCHECK, XT_DOCONDBRANCH, 1f, XT_DODO
2: 
    # dup i + c@ dup bl = if drop else
    .word XT_DUP, XT_I, XT_PLUS, XT_CFETCH, XT_DUP, XT_BL, XT_EQUAL, XT_DOCONDBRANCH, 3f, XT_DROP, XT_DOBRANCH, 4f
3: 
      # fat.lo if dup [char] A [char] Z 1+ within if bl or then then fat.nc
      .word XT_FATDOTLO, XT_DOCONDBRANCH, 5f, XT_DUP, XT_DOLITERAL, 0x41, XT_DOLITERAL, 0x5A, XT_1PLUS, XT_WITHIN, XT_DOCONDBRANCH, 5f, XT_BL, XT_OR
5:    .word XT_FATDOTNC
    # then
4:  # loop drop ;
    .word XT_DOLOOP, 2b
1:  .word XT_DROP, XT_EXIT
END FATDOTPART

# ================================================================================
# 0 value fat.ck                     \ checksum the parts must carry
# ================================================================================
VALUE "fat.ck", FATDOTCK, 0x0
/*
   long names: parts before the 8.3 entry, the last part first; each holds
   13 characters (UTF-16) and the checksum of the 8.3 name
*/
END FATDOTCK
# ================================================================================
# : fat.sum83 ( addr -- c )         \ checksum of the 11-byte 8.3 name at addr
# ================================================================================
COLON "fat.sum83", FATDOTSUM83 /* ( addr -- c ) checksum of the 11-byte 8.3 name at addr */
    # 0 swap #11 bounds do dup 1 and 7 lshift swap 1 rshift + i c@ + $FF and loop ;
    .word XT_ZERO, XT_SWAP, XT_DOLITERAL, 0xB, XT_BOUNDS, XT_DODO
1:  .word XT_DUP, XT_ONE, XT_AND, XT_DOLITERAL, 0x7, XT_LSHIFT, XT_SWAP, XT_ONE, XT_RSHIFT, XT_PLUS, XT_I, XT_CFETCH, XT_PLUS, XT_DOLITERAL, 0xFF, XT_AND, XT_DOLOOP, 1b, XT_EXIT
END FATDOTSUM83
# ================================================================================
# : fat.co ( k -- off )             \ offset of character k (0-12) in a part
# ================================================================================
COLON "fat.co", FATDOTCO /* ( k -- off ) offset of character k (0-12) in a part */
    # dup 5 < if 2* 1+ exit then
    .word XT_DUP, XT_DOLITERAL, 0x5, XT_LESS, XT_DOCONDBRANCH, 1f, XT_2STAR, XT_1PLUS, XT_FINISH
1: 
    # dup #11 < if 5 - 2* #14 + exit then
    .word XT_DUP, XT_DOLITERAL, 0xB, XT_LESS, XT_DOCONDBRANCH, 2f, XT_DOLITERAL, 0x5, XT_MINUS, XT_2STAR, XT_DOLITERAL, 0xE, XT_PLUS, XT_FINISH
2: 
    # #11 - 2* #28 + ;
    .word XT_DOLITERAL, 0xB, XT_MINUS, XT_2STAR, XT_DOLITERAL, 0x1C, XT_PLUS, XT_EXIT
END FATDOTCO
# ================================================================================
# : fat.part? ( e k -- f )          \ e is part k of the name with checksum fat.ck
# ================================================================================
COLON "fat.part?", FATDOTPARTQ /* ( e k -- f ) e is part k of the name with checksum fat.ck */
    # over #11 + c@ $0F = >r over #13 + c@ fat.ck = r> and >r
    .word XT_OVER, XT_DOLITERAL, 0xB, XT_PLUS, XT_CFETCH, XT_DOLITERAL, 0xF, XT_EQUAL, XT_TO_R, XT_OVER, XT_DOLITERAL, 0xD, XT_PLUS, XT_CFETCH, XT_FATDOTCK, XT_EQUAL, XT_R_FROM, XT_AND, XT_TO_R
    # swap c@ dup $E5 <> swap $3F and rot = and r> and ;
    .word XT_SWAP, XT_CFETCH, XT_DUP, XT_DOLITERAL, 0xE5, XT_NOTEQUAL, XT_SWAP, XT_DOLITERAL, 0x3F, XT_AND, XT_ROT, XT_EQUAL, XT_AND, XT_R_FROM, XT_AND, XT_EXIT
END FATDOTPARTQ
# ===================================================================================
# : fat.parts ( h base -- n )       \ long-name parts of entry h (from base); 0: none
# ===================================================================================
COLON "fat.parts", FATDOTPARTS /* ( h base -- n ) long-name parts of entry h (from base); 0: none */
    # over fat.sum83 to fat.ck
    .word XT_OVER, XT_FATDOTSUM83, XT_DOTO, XT_FATDOTCK
    # #21 1 do
    .word XT_DOLITERAL, 0x15, XT_ONE, XT_DODO
1: 
    # over i fat.esz * - 2dup > if drop 2drop 0 unloop exit then
    .word XT_OVER, XT_I, XT_FATDOTESZ, XT_STAR, XT_MINUS, XT_2DUP, XT_GREATER, XT_DOCONDBRANCH, 2f, XT_DROP, XT_2DROP, XT_ZERO, XT_UNLOOP, XT_FINISH
2: 
    # dup i fat.part? 0= if drop 2drop 0 unloop exit then
    .word XT_DUP, XT_I, XT_FATDOTPARTQ, XT_ZEROEQUAL, XT_DOCONDBRANCH, 3f, XT_DROP, XT_2DROP, XT_ZERO, XT_UNLOOP, XT_FINISH
3: 
    # c@ $40 and if 2drop i unloop exit then
    .word XT_CFETCH, XT_DOLITERAL, 0x40, XT_AND, XT_DOCONDBRANCH, 4f, XT_2DROP, XT_I, XT_UNLOOP, XT_FINISH
4: 
    # loop 2drop 0 ;
    .word XT_DOLOOP, 1b, XT_2DROP, XT_ZERO, XT_EXIT
END FATDOTPARTS
# ================================================================================
# : fat.lchars ( e -- )             \ the characters of part e into fat.nb
# ================================================================================
COLON "fat.lchars", FATDOTLCHARS /* ( e -- ) the characters of part e into fat.nb */
    # #13 0 do
    .word XT_DOLITERAL, 0xD, XT_ZERO, XT_DODO
1: 
    # dup i fat.co + fat.w@ dup 0= if 2drop unloop exit then
    .word XT_DUP, XT_I, XT_FATDOTCO, XT_PLUS, XT_FATDOTWAT, XT_DUP, XT_ZEROEQUAL, XT_DOCONDBRANCH, 2f, XT_2DROP, XT_UNLOOP, XT_FINISH
2: 
    # dup bl $7F within 0= if drop [char] ? then fat.nc
    .word XT_DUP, XT_BL, XT_DOLITERAL, 0x7F, XT_WITHIN, XT_ZEROEQUAL, XT_DOCONDBRANCH, 3f, XT_DROP, XT_DOLITERAL, 0x3F
3:  .word XT_FATDOTNC
    # loop drop ;
    .word XT_DOLOOP, 1b, XT_DROP, XT_EXIT
END FATDOTLCHARS
# ================================================================================
# : fat.lfn ( h -- c-addr u true | false ) \ the long name of entry h in flash
# ================================================================================
COLON "fat.lfn", FATDOTLFN /* ( h -- c-addr u true | false ) the long name of entry h in flash */
    # dup fat.root fat.parts ?dup 0= if drop false exit then
    .word XT_DUP, XT_FATDOTROOT, XT_FATDOTPARTS, XT_QDUP, XT_ZEROEQUAL, XT_DOCONDBRANCH, 1f, XT_DROP, XT_FALSE, XT_FINISH
1: 
    # 0 to fat.nl
    .word XT_ZERO, XT_DOTO, XT_FATDOTNL
    # 0 do dup i 1+ fat.esz * - fat.lchars loop
    .word XT_ZERO, XT_DODO
2:  .word XT_DUP, XT_I, XT_1PLUS, XT_FATDOTESZ, XT_STAR, XT_MINUS, XT_FATDOTLCHARS, XT_DOLOOP, 2b
    # drop fat.nb fat.nl true ;
    .word XT_DROP, XT_FATDOTNB, XT_FATDOTNL, XT_TRUE, XT_EXIT
END FATDOTLFN
# ================================================================================
# : fat.held? ( e base -- f )       \ long-name entry e belongs to an 8.3 entry
# ================================================================================
COLON "fat.held?", FATDOTHELDQ /* ( e base -- f ) long-name entry e belongs to an 8.3 entry */
    # >r dup
    .word XT_TO_R, XT_DUP
    # begin
1:  # fat.esz + dup r@ fat.sec + u< 0= if 2drop r> drop false exit then
    .word XT_FATDOTESZ, XT_PLUS, XT_DUP, XT_R_FETCH, XT_FATDOTSEC, XT_PLUS, XT_ULESS, XT_ZEROEQUAL, XT_DOCONDBRANCH, 2f, XT_2DROP, XT_R_FROM, XT_DROP, XT_FALSE, XT_FINISH
2: 
    # dup #11 + c@ $0F <>
    .word XT_DUP, XT_DOLITERAL, 0xB, XT_PLUS, XT_CFETCH, XT_DOLITERAL, 0xF, XT_NOTEQUAL
    # until
    .word XT_DOCONDBRANCH, 1b
    # dup c@ dup 0= swap $E5 = or if 2drop r> drop false exit then
    .word XT_DUP, XT_CFETCH, XT_DUP, XT_ZEROEQUAL, XT_SWAP, XT_DOLITERAL, 0xE5, XT_EQUAL, XT_OR, XT_DOCONDBRANCH, 3f, XT_2DROP, XT_R_FROM, XT_DROP, XT_FALSE, XT_FINISH
3: 
    # tuck swap - fat.esz / swap r> fat.parts swap < 0= ;
    .word XT_TUCK, XT_SWAP, XT_MINUS, XT_FATDOTESZ, XT_SLASH, XT_SWAP, XT_R_FROM, XT_FATDOTPARTS, XT_SWAP, XT_LESS, XT_ZEROEQUAL, XT_EXIT
END FATDOTHELDQ

# ================================================================================
# : fat.name ( h -- c-addr u )      \ the long name, else the 8.3 name (case bits)
# ================================================================================
COLON "fat.name", FATDOTNAME /* ( h -- c-addr u ) the long name, else the 8.3 name (case bits) */
    # dup fat.lfn if rot drop exit then
    .word XT_DUP, XT_FATDOTLFN, XT_DOCONDBRANCH, 1f, XT_ROT, XT_DROP, XT_FINISH
1: 
    # 0 to fat.nl
    .word XT_ZERO, XT_DOTO, XT_FATDOTNL
    # dup 8 2 pick #12 + c@ 8 and fat.part
    .word XT_DUP, XT_DOLITERAL, 0x8, XT_TWO, XT_PICK, XT_DOLITERAL, 0xC, XT_PLUS, XT_CFETCH, XT_DOLITERAL, 0x8, XT_AND, XT_FATDOTPART
    # dup 8 + c@ bl <> if
    .word XT_DUP, XT_DOLITERAL, 0x8, XT_PLUS, XT_CFETCH, XT_BL, XT_NOTEQUAL, XT_DOCONDBRANCH, 2f
    # [char] . fat.nc dup 8 + 3 2 pick #12 + c@ #16 and fat.part
    .word XT_DOLITERAL, 0x2E, XT_FATDOTNC, XT_DUP, XT_DOLITERAL, 0x8, XT_PLUS, XT_DOLITERAL, 0x3, XT_TWO, XT_PICK, XT_DOLITERAL, 0xC, XT_PLUS, XT_CFETCH, XT_DOLITERAL, 0x10, XT_AND, XT_FATDOTPART
    # then drop fat.nb fat.nl ;
2:  .word XT_DROP, XT_FATDOTNB, XT_FATDOTNL, XT_EXIT
END FATDOTNAME

# ================================================================================
# : fat.find ( c-addr u -- h | 0 )  \ the last live FAT entry named c-addr u
# ================================================================================
COLON "fat.find", FATDOTFIND /* ( c-addr u -- h | 0 ) the last live FAT entry named c-addr u */
    # 0 fat.first
    .word XT_ZERO, XT_FATDOTFIRST
    # begin ?dup while
1:  .word XT_QDUP, XT_DOCONDBRANCH, 2f
    # 2over 2 pick fat.name compare 0= if nip dup then
    .word XT_2OVER, XT_TWO, XT_PICK, XT_FATDOTNAME, XT_COMPARE, XT_ZEROEQUAL, XT_DOCONDBRANCH, 3f, XT_NIP, XT_DUP
3: 
    # fat.next
    .word XT_FATDOTNEXT
    # repeat nip nip ;
    .word XT_DOBRANCH, 1b
2:  .word XT_NIP, XT_NIP, XT_EXIT
END FATDOTFIND
# ================================================================================
# : fat.file? ( c-addr u -- addr len true | false ) \ in the FAT only
# ================================================================================
COLON "fat.file?", FATDOTFILEQ /* ( c-addr u -- addr len true | false ) in the FAT only */
    # fat.find dup if fat.data true then ;
    .word XT_FATDOTFIND, XT_DUP, XT_DOCONDBRANCH, 1f, XT_FATDOTDATA, XT_TRUE
1:  .word XT_EXIT
END FATDOTFILEQ

# --- writing: sectors, journal, FAT ---

# ===================================================================================
# flash.page buffer: fat.buf         \ a sector in RAM: directory, FAT or boot sector
# ===================================================================================
NVARIABLE "fat.buf", FATDOTBUF, 1024
END FATDOTBUF
# ================================================================================
# $31544146 constant fat.magic       \ "FAT1": the journal flag is set
# ================================================================================
CONSTANT "fat.magic", FATDOTMAGIC, 0x31544146
END FATDOTMAGIC
# ================================================================================
# 0 value fat.stop                   \ tests: stop a write after step n (fat.step)
# ================================================================================
VALUE "fat.stop", FATDOTSTOP, 0x0
END FATDOTSTOP
# ================================================================================
# : fat.step ( n -- ) fat.stop = abort" fat: stopped (test)" ;
# ================================================================================
COLON "fat.step", FATDOTSTEP
.word XT_FATDOTSTOP, XT_EQUAL
STRING "fat: stopped (test)"
.word XT_QABORT, XT_EXIT
END FATDOTSTEP
# [undefined] flash.program [if]     \ an image without it: one !i a cell (slow)
# : flash.program ( src dst len -- ) fs.program ;
# [then]
# ===================================================================================
# #256 buffer: fat.bb                \ fat.prog: a source in flash, a chunk at a time
# ===================================================================================
NVARIABLE "fat.bb", FATDOTBB, 64
END FATDOTBB
# ========================================================================================
# : fat.prog ( src dst len -- )     \ flash.program, a source in the XIP window via fat.bb
# ========================================================================================
COLON "fat.prog", FATDOTPROG /* ( src dst len -- ) flash.program, a source in the XIP window via fat.bb */
    # 2 pick $F0000000 and $10000000 <> if flash.program exit then
    .word XT_TWO, XT_PICK, XT_DOLITERAL, 0xF0000000, XT_AND, XT_DOLITERAL, 0x10000000, XT_NOTEQUAL, XT_DOCONDBRANCH, 1f, XT_FLASHDOTPROGRAM, XT_FINISH
1: 
    # begin dup while
    .word XT_DUP, XT_DOCONDBRANCH, 2f
    # >r over fat.bb r@ #256 min move
    .word XT_TO_R, XT_OVER, XT_FATDOTBB, XT_R_FETCH, XT_DOLITERAL, 0x100, XT_MIN, XT_MOVE
    # fat.bb over r@ #256 min flash.program
    .word XT_FATDOTBB, XT_OVER, XT_R_FETCH, XT_DOLITERAL, 0x100, XT_MIN, XT_FLASHDOTPROGRAM
    # swap #256 + swap #256 + r> #256 - 0 max
    .word XT_SWAP, XT_DOLITERAL, 0x100, XT_PLUS, XT_SWAP, XT_DOLITERAL, 0x100, XT_PLUS, XT_R_FROM, XT_DOLITERAL, 0x100, XT_MINUS, XT_ZERO, XT_MAX
    # repeat drop 2drop ;
    .word XT_DOBRANCH, 1b
2:  .word XT_DROP, XT_2DROP, XT_EXIT
END FATDOTPROG
# ================================================================================
# : fat.put ( src dst -- ) dup flash.erase fat.sec fat.prog ;   \ a whole sector
# ================================================================================
COLON "fat.put", FATDOTPUT
.word XT_DUP, XT_FLASH_ERASE, XT_FATDOTSEC, XT_FATDOTPROG, XT_EXIT
END FATDOTPUT
# =================================================================================
# : fat.same? ( a1 a2 -- f )        \ two sectors alike (compare ignores case here)
# =================================================================================
COLON "fat.same?", FATDOTSAMEQ /* ( a1 a2 -- f ) two sectors alike (compare ignores case here) */
    # fat.sec 0 do
    .word XT_FATDOTSEC, XT_ZERO, XT_DODO
1: 
    # over i + @ over i + @ <> if 2drop false unloop exit then
    .word XT_OVER, XT_I, XT_PLUS, XT_FETCH, XT_OVER, XT_I, XT_PLUS, XT_FETCH, XT_NOTEQUAL, XT_DOCONDBRANCH, 2f, XT_2DROP, XT_FALSE, XT_UNLOOP, XT_FINISH
2: 
    # cell +loop 2drop true ;
    .word XT_CELL, XT_DOPLUSLOOP, 1b, XT_2DROP, XT_TRUE, XT_EXIT
END FATDOTSAMEQ
# ================================================================================
# : fat.sum ( addr -- x ) 0 swap fat.sec bounds do i @ + cell +loop ;
# ================================================================================
COLON "fat.sum", FATDOTSUM
.word XT_ZERO, XT_SWAP, XT_FATDOTSEC, XT_BOUNDS, XT_DODO
1: .word XT_I, XT_FETCH, XT_PLUS, XT_CELL, XT_DOPLUSLOOP, 1b, XT_EXIT
END FATDOTSUM
# ================================================================================
# : fat.w! ( u addr -- ) 2dup c! swap #8 rshift swap 1+ c! ;
# ================================================================================
COLON "fat.w!", FATDOTWBANG
.word XT_2DUP, XT_CSTORE, XT_SWAP, XT_DOLITERAL, 0x8, XT_RSHIFT, XT_SWAP, XT_1PLUS, XT_CSTORE, XT_EXIT
END FATDOTWBANG
# ================================================================================
# : fat.l! ( u addr -- ) 2dup fat.w! swap #16 rshift swap 2 + fat.w! ;
# ================================================================================
COLON "fat.l!", FATDOTLBANG
.word XT_2DUP, XT_FATDOTWBANG, XT_SWAP, XT_DOLITERAL, 0x10, XT_RSHIFT, XT_SWAP, XT_TWO, XT_PLUS, XT_FATDOTWBANG, XT_EXIT
END FATDOTLBANG
# =======================================================================================
# : fat.in? ( h -- f )              \ the entry's clusters inside the area (FAT not read)
# =======================================================================================
COLON "fat.in?", FATDOTINQ /* ( h -- f ) the entry's clusters inside the area (FAT not read) */
    # dup fat.clu swap fat.size fat.ncl over + fat.top > 0= swap 2 < 0= and ;
    .word XT_DUP, XT_FATDOTCLU, XT_SWAP, XT_FATDOTSIZE, XT_FATDOTNCL, XT_OVER, XT_PLUS, XT_FATDOTTOP, XT_GREATER, XT_ZEROEQUAL, XT_SWAP, XT_TWO, XT_LESS, XT_ZEROEQUAL, XT_AND, XT_EXIT
END FATDOTINQ
# ================================================================================
# : fat.ent! ( v c -- )             \ FAT12 entry of cluster c in fat.buf
# ================================================================================
COLON "fat.ent!", FATDOTENTBANG /* ( v c -- ) FAT12 entry of cluster c in fat.buf */
    # dup 2/ over + fat.buf + swap 1 and if
    .word XT_DUP, XT_2SLASH, XT_OVER, XT_PLUS, XT_FATDOTBUF, XT_PLUS, XT_SWAP, XT_ONE, XT_AND, XT_DOCONDBRANCH, 1f
    # over 4 lshift over c@ $0F and or over c!
    .word XT_OVER, XT_FOUR, XT_LSHIFT, XT_OVER, XT_CFETCH, XT_DOLITERAL, 0xF, XT_AND, XT_OR, XT_OVER, XT_CSTORE
    # swap 4 rshift swap 1+ c!
    .word XT_SWAP, XT_FOUR, XT_RSHIFT, XT_SWAP, XT_1PLUS, XT_CSTORE
    # else
    .word XT_DOBRANCH, 2f
1: 
    # 2dup c! swap #8 rshift $0F and swap 1+
    .word XT_2DUP, XT_CSTORE, XT_SWAP, XT_DOLITERAL, 0x8, XT_RSHIFT, XT_DOLITERAL, 0xF, XT_AND, XT_SWAP, XT_1PLUS
    # dup c@ $F0 and rot or swap c!
    .word XT_DUP, XT_CFETCH, XT_DOLITERAL, 0xF0, XT_AND, XT_ROT, XT_OR, XT_SWAP, XT_CSTORE
    # then ;
2:  .word XT_EXIT
END FATDOTENTBANG
# ================================================================================
# : fat.chain ( c n -- )            \ clusters c .. c+n-1 as one chain in fat.buf
# ================================================================================
COLON "fat.chain", FATDOTCHAIN /* ( c n -- ) clusters c .. c+n-1 as one chain in fat.buf */
    # 1- 0 ?do dup 1+ over fat.ent! 1+ loop $FFF swap fat.ent! ;
    .word XT_1MINUS, XT_ZERO, XT_QDOCHECK, XT_DOCONDBRANCH, 1f, XT_DODO
2:  .word XT_DUP, XT_1PLUS, XT_OVER, XT_FATDOTENTBANG, XT_1PLUS, XT_DOLOOP, 2b
1:  .word XT_DOLITERAL, 0xFFF, XT_SWAP, XT_FATDOTENTBANG, XT_EXIT
END FATDOTCHAIN
# ================================================================================
# : fat.mkfat ( -- )                \ the FAT for the directory, into fat.buf
# ================================================================================
COLON "fat.mkfat", FATDOTMKFAT /* ( -- ) the FAT for the directory, into fat.buf */
    # fat.buf fat.sec 0 fill
    .word XT_FATDOTBUF, XT_FATDOTSEC, XT_ZERO, XT_FILL
    # fat.boot #21 + c@ $F00 or 0 fat.ent! $FFF 1 fat.ent!
    .word XT_FATDOTBOOT, XT_DOLITERAL, 0x15, XT_PLUS, XT_CFETCH, XT_DOLITERAL, 0xF00, XT_OR, XT_ZERO, XT_FATDOTENTBANG, XT_DOLITERAL, 0xFFF, XT_ONE, XT_FATDOTENTBANG
    # fat.root
    .word XT_FATDOTROOT
    # begin dup fat.end? 0= while
1:  .word XT_DUP, XT_FATDOTENDQ, XT_ZEROEQUAL, XT_DOCONDBRANCH, 2f
    # dup fat.used? over fat.in? and if
    .word XT_DUP, XT_FATDOTUSEDQ, XT_OVER, XT_FATDOTINQ, XT_AND, XT_DOCONDBRANCH, 3f
      # dup fat.size fat.ncl ?dup if over fat.clu swap fat.chain then
      .word XT_DUP, XT_FATDOTSIZE, XT_FATDOTNCL, XT_QDUP, XT_DOCONDBRANCH, 3f, XT_OVER, XT_FATDOTCLU, XT_SWAP, XT_FATDOTCHAIN
3: 
    # then fat.esz +
    .word XT_FATDOTESZ, XT_PLUS
    # repeat drop ;
    .word XT_DOBRANCH, 1b
2:  .word XT_DROP, XT_EXIT
END FATDOTMKFAT
# =================================================================================
# : fat.clean? ( -- f )             \ every file contiguous: the FAT may be rebuilt
# =================================================================================
COLON "fat.clean?", FATDOTCLEANQ /* ( -- f ) every file contiguous: the FAT may be rebuilt */
    # fat.root
    .word XT_FATDOTROOT
    # begin dup fat.end? 0= while
1:  .word XT_DUP, XT_FATDOTENDQ, XT_ZEROEQUAL, XT_DOCONDBRANCH, 2f
    # dup fat.used? if dup fat.ok? 0= if drop false exit then then fat.esz +
    .word XT_DUP, XT_FATDOTUSEDQ, XT_DOCONDBRANCH, 3f, XT_DUP, XT_FATDOTOKQ, XT_ZEROEQUAL, XT_DOCONDBRANCH, 3f, XT_DROP, XT_FALSE, XT_FINISH
3:  .word XT_FATDOTESZ, XT_PLUS
    # repeat drop true ;
    .word XT_DOBRANCH, 1b
2:  .word XT_DROP, XT_TRUE, XT_EXIT
END FATDOTCLEANQ
# ================================================================================
# : fat.fix ( -- )                  \ the FAT rebuilt, written if it differs
# ================================================================================
COLON "fat.fix", FATDOTFIX /* ( -- ) the FAT rebuilt, written if it differs */
    # fat.mkfat fat.buf fat.fat fat.same? 0= if
    .word XT_FATDOTMKFAT, XT_FATDOTBUF, XT_FATDOTFAT, XT_FATDOTSAMEQ, XT_ZEROEQUAL, XT_DOCONDBRANCH, 1f
    # fat.fat flash.erase 5 fat.step fat.buf fat.fat fat.sec fat.prog 6 fat.step
    .word XT_FATDOTFAT, XT_FLASH_ERASE, XT_DOLITERAL, 0x5, XT_FATDOTSTEP, XT_FATDOTBUF, XT_FATDOTFAT, XT_FATDOTSEC, XT_FATDOTPROG, XT_DOLITERAL, 0x6, XT_FATDOTSTEP
    # then ;
1:  .word XT_EXIT
END FATDOTFIX
# ================================================================================
# : fat.flag ( -- )                 \ the journal (sector 1) is complete
# ================================================================================
COLON "fat.flag", FATDOTFLAG /* ( -- ) the journal (sector 1) is complete */
    # 2 fat.s flash.erase fat.magic 2 fat.s !i 1 fat.s fat.sum 2 fat.s cell+ !i ;
    .word XT_TWO, XT_FATDOTS, XT_FLASH_ERASE, XT_FATDOTMAGIC, XT_TWO, XT_FATDOTS, XT_STORE_I, XT_ONE, XT_FATDOTS, XT_FATDOTSUM, XT_TWO, XT_FATDOTS, XT_CELLPLUS, XT_STORE_I, XT_EXIT
END FATDOTFLAG
# ===================================================================================
# : fat.commit ( -- )               \ fat.buf, the new directory page, by the journal
# ===================================================================================
COLON "fat.commit", FATDOTCOMMIT /* ( -- ) fat.buf, the new directory page, by the journal */
    # fat.buf 1 fat.s fat.put 1 fat.step fat.flag 2 fat.step
    .word XT_FATDOTBUF, XT_ONE, XT_FATDOTS, XT_FATDOTPUT, XT_ONE, XT_FATDOTSTEP, XT_FATDOTFLAG, XT_TWO, XT_FATDOTSTEP
    # fat.root flash.erase 3 fat.step fat.buf fat.root fat.sec fat.prog 4 fat.step
    .word XT_FATDOTROOT, XT_FLASH_ERASE, XT_DOLITERAL, 0x3, XT_FATDOTSTEP, XT_FATDOTBUF, XT_FATDOTROOT, XT_FATDOTSEC, XT_FATDOTPROG, XT_FOUR, XT_FATDOTSTEP
    # fat.fix 2 fat.s flash.erase 7 fat.step ;
    .word XT_FATDOTFIX, XT_TWO, XT_FATDOTS, XT_FLASH_ERASE, XT_DOLITERAL, 0x7, XT_FATDOTSTEP, XT_EXIT
END FATDOTCOMMIT
# ================================================================================
# : fat.mend ( -- )                 \ finish a commit a power cut stopped
# ================================================================================
COLON "fat.mend", FATDOTMEND /* ( -- ) finish a commit a power cut stopped */
    # fat.valid? 0= if exit then
    .word XT_FATDOTVALIDQ, XT_ZEROEQUAL, XT_DOCONDBRANCH, 1f, XT_FINISH
1: 
    # 2 fat.s @ fat.magic <> if exit then
    .word XT_TWO, XT_FATDOTS, XT_FETCH, XT_FATDOTMAGIC, XT_NOTEQUAL, XT_DOCONDBRANCH, 2f, XT_FINISH
2: 
    # 2 fat.s cell+ @ 1 fat.s fat.sum = if
    .word XT_TWO, XT_FATDOTS, XT_CELLPLUS, XT_FETCH, XT_ONE, XT_FATDOTS, XT_FATDOTSUM, XT_EQUAL, XT_DOCONDBRANCH, 3f
    # 1 fat.s fat.root fat.same? 0= if 1 fat.s fat.root fat.put then
    .word XT_ONE, XT_FATDOTS, XT_FATDOTROOT, XT_FATDOTSAMEQ, XT_ZEROEQUAL, XT_DOCONDBRANCH, 4f, XT_ONE, XT_FATDOTS, XT_FATDOTROOT, XT_FATDOTPUT
4: 
    # fat.fix
    .word XT_FATDOTFIX
    # then 2 fat.s flash.erase ;
3:  .word XT_TWO, XT_FATDOTS, XT_FLASH_ERASE, XT_EXIT
END FATDOTMEND

# --- writing: free space, names, files ---

# ================================================================================
# fat.mapn buffer: fat.map           \ fat.mark: 1 for each cluster in use
# ================================================================================
NVARIABLE "fat.map", FATDOTMAP, 256
END FATDOTMAP
# ================================================================================
# : fat.mark ( -- )                 \ fat.map: the clusters of the files
# ================================================================================
COLON "fat.mark", FATDOTMARK /* ( -- ) fat.map: the clusters of the files */
    # fat.map fat.top 0 fill
    .word XT_FATDOTMAP, XT_FATDOTTOP, XT_ZERO, XT_FILL
    # fat.root
    .word XT_FATDOTROOT
    # begin dup fat.end? 0= while
1:  .word XT_DUP, XT_FATDOTENDQ, XT_ZEROEQUAL, XT_DOCONDBRANCH, 2f
    # dup fat.used? over fat.in? and if
    .word XT_DUP, XT_FATDOTUSEDQ, XT_OVER, XT_FATDOTINQ, XT_AND, XT_DOCONDBRANCH, 3f
      # dup fat.size fat.ncl 0 ?do 1 over fat.clu i + fat.map + c! loop
      .word XT_DUP, XT_FATDOTSIZE, XT_FATDOTNCL, XT_ZERO, XT_QDOCHECK, XT_DOCONDBRANCH, 3f, XT_DODO
4:    .word XT_ONE, XT_OVER, XT_FATDOTCLU, XT_I, XT_PLUS, XT_FATDOTMAP, XT_PLUS, XT_CSTORE, XT_DOLOOP, 4b
3: 
    # then fat.esz +
    .word XT_FATDOTESZ, XT_PLUS
    # repeat drop ;
    .word XT_DOBRANCH, 1b
2:  .word XT_DROP, XT_EXIT
END FATDOTMARK
# ================================================================================
# : fat.run ( n -- c | 0 )          \ the first free run of n clusters; 0 for none
# ================================================================================
COLON "fat.run", FATDOTRUN /* ( n -- c | 0 ) the first free run of n clusters; 0 for none */
    # dup 0= if exit then
    .word XT_DUP, XT_ZEROEQUAL, XT_DOCONDBRANCH, 1f, XT_FINISH
1: 
    # fat.mark 0 fat.top 2 do
    .word XT_FATDOTMARK, XT_ZERO, XT_FATDOTTOP, XT_TWO, XT_DODO
2: 
    # i fat.map + c@ if drop 0 else 1+ then
    .word XT_I, XT_FATDOTMAP, XT_PLUS, XT_CFETCH, XT_DOCONDBRANCH, 3f, XT_DROP, XT_ZERO, XT_DOBRANCH, 4f
3:  .word XT_1PLUS
4: 
    # 2dup = if drop i 1+ swap - unloop exit then
    .word XT_2DUP, XT_EQUAL, XT_DOCONDBRANCH, 5f, XT_DROP, XT_I, XT_1PLUS, XT_SWAP, XT_MINUS, XT_UNLOOP, XT_FINISH
5: 
    # loop 2drop 0 ;
    .word XT_DOLOOP, 2b, XT_2DROP, XT_ZERO, XT_EXIT
END FATDOTRUN
# ================================================================================
# : fat.total ( -- u )              \ bytes free in all
# ================================================================================
COLON "fat.total", FATDOTTOTAL /* ( -- u ) bytes free in all */
    # fat.valid? 0= if 0 exit then
    .word XT_FATDOTVALIDQ, XT_ZEROEQUAL, XT_DOCONDBRANCH, 1f, XT_ZERO, XT_FINISH
1: 
    # fat.mark 0 fat.top 2 do i fat.map + c@ 0= if 1+ then loop fat.sec * ;
    .word XT_FATDOTMARK, XT_ZERO, XT_FATDOTTOP, XT_TWO, XT_DODO
2:  .word XT_I, XT_FATDOTMAP, XT_PLUS, XT_CFETCH, XT_ZEROEQUAL, XT_DOCONDBRANCH, 3f, XT_1PLUS
3:  .word XT_DOLOOP, 2b, XT_FATDOTSEC, XT_STAR, XT_EXIT
END FATDOTTOTAL
# ================================================================================
# : fat.free ( -- u )               \ bytes of the largest free run
# ================================================================================
COLON "fat.free", FATDOTFREE /* ( -- u ) bytes of the largest free run */
    # fat.valid? 0= if 0 exit then
    .word XT_FATDOTVALIDQ, XT_ZEROEQUAL, XT_DOCONDBRANCH, 1f, XT_ZERO, XT_FINISH
1: 
    # fat.mark 0 0 fat.top 2 do
    .word XT_FATDOTMARK, XT_ZERO, XT_ZERO, XT_FATDOTTOP, XT_TWO, XT_DODO
2: 
    # i fat.map + c@ if drop 0 else 1+ then tuck max swap
    .word XT_I, XT_FATDOTMAP, XT_PLUS, XT_CFETCH, XT_DOCONDBRANCH, 3f, XT_DROP, XT_ZERO, XT_DOBRANCH, 4f
3:  .word XT_1PLUS
4:  .word XT_TUCK, XT_MAX, XT_SWAP
    # loop drop fat.sec * ;
    .word XT_DOLOOP, 2b, XT_DROP, XT_FATDOTSEC, XT_STAR, XT_EXIT
END FATDOTFREE

# ================================================================================
# #11 buffer: fat.n83                \ fat.8.3?: the name as in a directory entry
# ================================================================================
NVARIABLE "fat.n83", FATDOTN83, 3
END FATDOTN83
# ================================================================================
# 0 value fat.case                   \ ... its case bits (entry byte 12)
# ================================================================================
VALUE "fat.case", FATDOTCASE, 0x0
END FATDOTCASE
# ================================================================================
# 0 value fat.o                      \ fat.part!: offset of the part in fat.n83
# ================================================================================
VALUE "fat.o", FATDOTO, 0x0
END FATDOTO
# ================================================================================
# 0 value fat.lc                     \ ... lower case letters in the part
# ================================================================================
VALUE "fat.lc", FATDOTLC, 0x0
END FATDOTLC
# ================================================================================
# 0 value fat.uc                     \ ... upper case letters in the part
# ================================================================================
VALUE "fat.uc", FATDOTUC, 0x0
END FATDOTUC
# ================================================================================
# 0 value fat.x                      \ ... the name does not fit 8.3
# ================================================================================
VALUE "fat.x", FATDOTX, 0x0
END FATDOTX
# ================================================================================
# : fat.ok-c? ( c -- f )            \ allowed in an 8.3 name
# ================================================================================
COLON "fat.ok-c?", FATDOTOKMINUSCQ /* ( c -- f ) allowed in an 8.3 name */
    # dup [char] 0 [char] 9 1+ within
    .word XT_DUP, XT_DOLITERAL, 0x30, XT_DOLITERAL, 0x39, XT_1PLUS, XT_WITHIN
    # over [char] A [char] Z 1+ within or
    .word XT_OVER, XT_DOLITERAL, 0x41, XT_DOLITERAL, 0x5A, XT_1PLUS, XT_WITHIN, XT_OR
    # over [char] a [char] z 1+ within or
    .word XT_OVER, XT_DOLITERAL, 0x61, XT_DOLITERAL, 0x7A, XT_1PLUS, XT_WITHIN, XT_OR
    # over $7B = or over $7D = or if drop true exit then   \ by number: snag 60
    .word XT_OVER, XT_DOLITERAL, 0x7B, XT_EQUAL, XT_OR, XT_OVER, XT_DOLITERAL, 0x7D, XT_EQUAL, XT_OR, XT_DOCONDBRANCH, 1f, XT_DROP, XT_TRUE, XT_FINISH
1: 

    # >r s" !#$%&'()-@^_`~" 2dup r> cscan nip swap < nip ;
    .word XT_TO_R
    STRING "!#$%&'()-@^_`~"
    .word XT_2DUP, XT_R_FROM, XT_CSCAN, XT_NIP, XT_SWAP, XT_LESS, XT_NIP, XT_EXIT
END FATDOTOKMINUSCQ
# ================================================================================
# : fat.part! ( c-addr u max bit off -- ) \ one part of the name, upper case
# ================================================================================
COLON "fat.part!", FATDOTPARTBANG /* ( c-addr u max bit off -- ) one part of the name, upper case */
    # to fat.o >r over < over 0= or if 2drop r> drop true to fat.x exit then
    .word XT_DOTO, XT_FATDOTO, XT_TO_R, XT_OVER, XT_LESS, XT_OVER, XT_ZEROEQUAL, XT_OR, XT_DOCONDBRANCH, 1f, XT_2DROP, XT_R_FROM, XT_DROP, XT_TRUE, XT_DOTO, XT_FATDOTX, XT_FINISH
1: 
    # 0 to fat.lc 0 to fat.uc
    .word XT_ZERO, XT_DOTO, XT_FATDOTLC, XT_ZERO, XT_DOTO, XT_FATDOTUC
    # 0 ?do
    .word XT_ZERO, XT_QDOCHECK, XT_DOCONDBRANCH, 2f, XT_DODO
3: 
    # dup i + c@ dup fat.ok-c? 0= if true to fat.x then
    .word XT_DUP, XT_I, XT_PLUS, XT_CFETCH, XT_DUP, XT_FATDOTOKMINUSCQ, XT_ZEROEQUAL, XT_DOCONDBRANCH, 4f, XT_TRUE, XT_DOTO, XT_FATDOTX
4: 
    # dup [char] A [char] Z 1+ within if true to fat.uc then
    .word XT_DUP, XT_DOLITERAL, 0x41, XT_DOLITERAL, 0x5A, XT_1PLUS, XT_WITHIN, XT_DOCONDBRANCH, 5f, XT_TRUE, XT_DOTO, XT_FATDOTUC
5: 
    # dup [char] a [char] z 1+ within if true to fat.lc bl xor then
    .word XT_DUP, XT_DOLITERAL, 0x61, XT_DOLITERAL, 0x7A, XT_1PLUS, XT_WITHIN, XT_DOCONDBRANCH, 6f, XT_TRUE, XT_DOTO, XT_FATDOTLC, XT_BL, XT_XOR
6: 
    # fat.n83 fat.o + i + c!
    .word XT_FATDOTN83, XT_FATDOTO, XT_PLUS, XT_I, XT_PLUS, XT_CSTORE
    # loop drop
    .word XT_DOLOOP, 3b
2:  .word XT_DROP
    # fat.lc fat.uc and if true to fat.x then
    .word XT_FATDOTLC, XT_FATDOTUC, XT_AND, XT_DOCONDBRANCH, 7f, XT_TRUE, XT_DOTO, XT_FATDOTX
7: 
    # r> fat.lc fat.uc 0= and if fat.case or to fat.case else drop then ;
    .word XT_R_FROM, XT_FATDOTLC, XT_FATDOTUC, XT_ZEROEQUAL, XT_AND, XT_DOCONDBRANCH, 8f, XT_FATDOTCASE, XT_OR, XT_DOTO, XT_FATDOTCASE, XT_DOBRANCH, 9f
8:  .word XT_DROP
9:  .word XT_EXIT
END FATDOTPARTBANG
# ==================================================================================
# : fat.8.3? ( c-addr u -- f )      \ "name.ext" fits 8.3: into fat.n83 and fat.case
# ==================================================================================
COLON "fat.8.3?", FATDOT8DOT3Q /* ( c-addr u -- f ) "name.ext" fits 8.3: into fat.n83 and fat.case */
    # fat.n83 #11 bl fill 0 to fat.case false to fat.x
    .word XT_FATDOTN83, XT_DOLITERAL, 0xB, XT_BL, XT_FILL, XT_ZERO, XT_DOTO, XT_FATDOTCASE, XT_FALSE, XT_DOTO, XT_FATDOTX
    # 2dup [char] . cscan nip
    .word XT_2DUP, XT_DOLITERAL, 0x2E, XT_CSCAN, XT_NIP
    # 2dup = if drop 8 8 0 fat.part! fat.x 0= exit then
    .word XT_2DUP, XT_EQUAL, XT_DOCONDBRANCH, 1f, XT_DROP, XT_DOLITERAL, 0x8, XT_DOLITERAL, 0x8, XT_ZERO, XT_FATDOTPARTBANG, XT_FATDOTX, XT_ZEROEQUAL, XT_FINISH
1: 
    # >r over r@ 8 8 0 fat.part!
    .word XT_TO_R, XT_OVER, XT_R_FETCH, XT_DOLITERAL, 0x8, XT_DOLITERAL, 0x8, XT_ZERO, XT_FATDOTPARTBANG
    # r> 1+ /string 3 #16 8 fat.part! fat.x 0= ;
    .word XT_R_FROM, XT_1PLUS, XT_SLASHSTRING, XT_DOLITERAL, 0x3, XT_DOLITERAL, 0x10, XT_DOLITERAL, 0x8, XT_FATDOTPARTBANG, XT_FATDOTX, XT_ZEROEQUAL, XT_EXIT
END FATDOT8DOT3Q
# ================================================================================
# : fat.lok-c? ( c -- f )           \ allowed in a long name
# ================================================================================
COLON "fat.lok-c?", FATDOTLOKMINUSCQ /* ( c -- f ) allowed in a long name */
    # dup bl $7F within 0= if drop false exit then
    .word XT_DUP, XT_BL, XT_DOLITERAL, 0x7F, XT_WITHIN, XT_ZEROEQUAL, XT_DOCONDBRANCH, 1f, XT_DROP, XT_FALSE, XT_FINISH
1: 
    # dup [char] " = over $5C = or if drop false exit then
    .word XT_DUP, XT_DOLITERAL, 0x22, XT_EQUAL, XT_OVER, XT_DOLITERAL, 0x5C, XT_EQUAL, XT_OR, XT_DOCONDBRANCH, 2f, XT_DROP, XT_FALSE, XT_FINISH
2: 
    # >r s" */:<>?|" 2dup r> cscan nip swap < nip 0= ;
    .word XT_TO_R
    STRING "*/:<>?|"
    .word XT_2DUP, XT_R_FROM, XT_CSCAN, XT_NIP, XT_SWAP, XT_LESS, XT_NIP, XT_ZEROEQUAL, XT_EXIT
END FATDOTLOKMINUSCQ
# ================================================================================
# : fat.lname? ( c-addr u -- f )    \ a name the FAT can hold
# ================================================================================
COLON "fat.lname?", FATDOTLNAMEQ /* ( c-addr u -- f ) a name the FAT can hold */
    # dup 1 #256 within 0= if 2drop false exit then
    .word XT_DUP, XT_ONE, XT_DOLITERAL, 0x100, XT_WITHIN, XT_ZEROEQUAL, XT_DOCONDBRANCH, 1f, XT_2DROP, XT_FALSE, XT_FINISH
1: 
    # bounds ?do i c@ fat.lok-c? 0= if unloop false exit then loop true ;
    .word XT_BOUNDS, XT_QDOCHECK, XT_DOCONDBRANCH, 2f, XT_DODO
3:  .word XT_I, XT_CFETCH, XT_FATDOTLOKMINUSCQ, XT_ZEROEQUAL, XT_DOCONDBRANCH, 4f, XT_UNLOOP, XT_FALSE, XT_FINISH
4:  .word XT_DOLOOP, 3b
2:  .word XT_TRUE, XT_EXIT
END FATDOTLNAMEQ
# ================================================================================
# : fat.ext ( c-addr u -- c-addr2 u2 ) \ the text after the last ".", or empty
# ================================================================================
COLON "fat.ext", FATDOTEXT /* ( c-addr u -- c-addr2 u2 ) the text after the last ".", or empty */
    # 2dup + >r 0 -rot bounds ?do i c@ [char] . = if drop i 1+ then loop
    .word XT_2DUP, XT_PLUS, XT_TO_R, XT_ZERO, XT_MROT, XT_BOUNDS, XT_QDOCHECK, XT_DOCONDBRANCH, 1f, XT_DODO
2:  .word XT_I, XT_CFETCH, XT_DOLITERAL, 0x2E, XT_EQUAL, XT_DOCONDBRANCH, 3f, XT_DROP, XT_I, XT_1PLUS
3:  .word XT_DOLOOP, 2b
1: 
    # ?dup if r> over - else r> 0 then ;
    .word XT_QDUP, XT_DOCONDBRANCH, 4f, XT_R_FROM, XT_OVER, XT_MINUS, XT_DOBRANCH, 5f
4:  .word XT_R_FROM, XT_ZERO
5:  .word XT_EXIT
END FATDOTEXT
# ======================================================================================
# : fat.ext! ( c-addr u -- )        \ an alias extension: 1-3 8.3 characters, upper case
# ======================================================================================
COLON "fat.ext!", FATDOTEXTBANG /* ( c-addr u -- ) an alias extension: 1-3 8.3 characters, upper case */
    # dup 1 4 within 0= if 2drop exit then
    .word XT_DUP, XT_ONE, XT_FOUR, XT_WITHIN, XT_ZEROEQUAL, XT_DOCONDBRANCH, 1f, XT_2DROP, XT_FINISH
1: 
    # 2dup bounds ?do i c@ fat.ok-c? 0= if 2drop unloop exit then loop
    .word XT_2DUP, XT_BOUNDS, XT_QDOCHECK, XT_DOCONDBRANCH, 2f, XT_DODO
3:  .word XT_I, XT_CFETCH, XT_FATDOTOKMINUSCQ, XT_ZEROEQUAL, XT_DOCONDBRANCH, 4f, XT_2DROP, XT_UNLOOP, XT_FINISH
4:  .word XT_DOLOOP, 3b
2: 
    # 0 do
    .word XT_ZERO, XT_DODO
5: 
    # dup i + c@ dup [char] a [char] z 1+ within if bl xor then fat.n83 8 + i + c!
    .word XT_DUP, XT_I, XT_PLUS, XT_CFETCH, XT_DUP, XT_DOLITERAL, 0x61, XT_DOLITERAL, 0x7A, XT_1PLUS, XT_WITHIN, XT_DOCONDBRANCH, 6f, XT_BL, XT_XOR
6:  .word XT_FATDOTN83, XT_DOLITERAL, 0x8, XT_PLUS, XT_I, XT_PLUS, XT_CSTORE
    # loop drop ;
    .word XT_DOLOOP, 5b, XT_DROP, XT_EXIT
END FATDOTEXTBANG
# ===================================================================================
# : fat.alias ( c-addr u slot -- )  \ fat.n83: ~nnnnnnn and the long name's extension
# ===================================================================================
COLON "fat.alias", FATDOTALIAS /* ( c-addr u slot -- ) fat.n83: ~nnnnnnn and the long name's extension */
    # fat.n83 #11 bl fill 0 to fat.case [char] ~ fat.n83 c!
    .word XT_FATDOTN83, XT_DOLITERAL, 0xB, XT_BL, XT_FILL, XT_ZERO, XT_DOTO, XT_FATDOTCASE, XT_DOLITERAL, 0x7E, XT_FATDOTN83, XT_CSTORE
    # 7 0 do #10 /mod swap [char] 0 + fat.n83 7 + i - c! loop drop
    .word XT_DOLITERAL, 0x7, XT_ZERO, XT_DODO
1:  .word XT_DOLITERAL, 0xA, XT_SLASHMOD, XT_SWAP, XT_DOLITERAL, 0x30, XT_PLUS, XT_FATDOTN83, XT_DOLITERAL, 0x7, XT_PLUS, XT_I, XT_MINUS, XT_CSTORE, XT_DOLOOP, 1b, XT_DROP
    # fat.ext fat.ext! ;
    .word XT_FATDOTEXT, XT_FATDOTEXTBANG, XT_EXIT
END FATDOTALIAS

# ================================================================================
# : fat.taken? ( -- f )             \ fat.n83 is the 8.3 name of an entry
# ================================================================================
COLON "fat.taken?", FATDOTTAKENQ /* ( -- f ) fat.n83 is the 8.3 name of an entry */
/*
   in fat.buf, the new directory page
*/
    # fat.ents 0 do
    .word XT_FATDOTENTS, XT_ZERO, XT_DODO
1: 
    # i fat.esz * fat.buf + dup c@ dup 0<> swap $E5 <> and over #11 + c@ $0F <> and if
    .word XT_I, XT_FATDOTESZ, XT_STAR, XT_FATDOTBUF, XT_PLUS, XT_DUP, XT_CFETCH, XT_DUP, XT_NOTZEROEQUAL, XT_SWAP, XT_DOLITERAL, 0xE5, XT_NOTEQUAL, XT_AND, XT_OVER, XT_DOLITERAL, 0xB, XT_PLUS, XT_CFETCH, XT_DOLITERAL, 0xF, XT_NOTEQUAL, XT_AND, XT_DOCONDBRANCH, 2f
      # #11 fat.n83 #11 compare 0= if true unloop exit then
      .word XT_DOLITERAL, 0xB, XT_FATDOTN83, XT_DOLITERAL, 0xB, XT_COMPARE, XT_ZEROEQUAL, XT_DOCONDBRANCH, 3f, XT_TRUE, XT_UNLOOP, XT_FINISH
3: 
    # else drop then
    .word XT_DOBRANCH, 4f
2:  .word XT_DROP
4: 
    # loop false ;
    .word XT_DOLOOP, 1b, XT_FALSE, XT_EXIT
END FATDOTTAKENQ
# ================================================================================
# : fat.run? ( n -- off )           \ the first n free entries in a row
# ================================================================================
COLON "fat.run?", FATDOTRUNQ /* ( n -- off ) the first n free entries in a row */
    # 0 fat.ents 0 do
    .word XT_ZERO, XT_FATDOTENTS, XT_ZERO, XT_DODO
1: 
    # i fat.esz * fat.buf + c@ dup 0= swap $E5 = or if 1+ else drop 0 then
    .word XT_I, XT_FATDOTESZ, XT_STAR, XT_FATDOTBUF, XT_PLUS, XT_CFETCH, XT_DUP, XT_ZEROEQUAL, XT_SWAP, XT_DOLITERAL, 0xE5, XT_EQUAL, XT_OR, XT_DOCONDBRANCH, 2f, XT_1PLUS, XT_DOBRANCH, 3f
2:  .word XT_DROP, XT_ZERO
3: 
    # 2dup = if drop i 1+ swap - fat.esz * unloop exit then
    .word XT_2DUP, XT_EQUAL, XT_DOCONDBRANCH, 4f, XT_DROP, XT_I, XT_1PLUS, XT_SWAP, XT_MINUS, XT_FATDOTESZ, XT_STAR, XT_UNLOOP, XT_FINISH
4: 
    # loop 2drop true abort" fat: directory full" ;
    .word XT_DOLOOP, 1b, XT_2DROP, XT_TRUE
    STRING "fat: directory full"
    .word XT_QABORT, XT_EXIT
END FATDOTRUNQ
# ================================================================================
# : fat.drop ( h base -- )          \ entry h and its long-name parts deleted
# ================================================================================
COLON "fat.drop", FATDOTDROP /* ( h base -- ) entry h and its long-name parts deleted */
    # over swap fat.parts 1+ 0 do $E5 over c! fat.esz - loop drop ;
    .word XT_OVER, XT_SWAP, XT_FATDOTPARTS, XT_1PLUS, XT_ZERO, XT_DODO
1:  .word XT_DOLITERAL, 0xE5, XT_OVER, XT_CSTORE, XT_FATDOTESZ, XT_MINUS, XT_DOLOOP, 1b, XT_DROP, XT_EXIT
END FATDOTDROP
# ================================================================================
# : fat.tidy ( -- )                 \ long-name entries of no 8.3 entry deleted
# ================================================================================
COLON "fat.tidy", FATDOTTIDY /* ( -- ) long-name entries of no 8.3 entry deleted */
    # fat.ents 0 do
    .word XT_FATDOTENTS, XT_ZERO, XT_DODO
1: 
    # i fat.esz * fat.buf +
    .word XT_I, XT_FATDOTESZ, XT_STAR, XT_FATDOTBUF, XT_PLUS
    # dup #11 + c@ $0F = over c@ dup 0<> swap $E5 <> and and if
    .word XT_DUP, XT_DOLITERAL, 0xB, XT_PLUS, XT_CFETCH, XT_DOLITERAL, 0xF, XT_EQUAL, XT_OVER, XT_CFETCH, XT_DUP, XT_NOTZEROEQUAL, XT_SWAP, XT_DOLITERAL, 0xE5, XT_NOTEQUAL, XT_AND, XT_AND, XT_DOCONDBRANCH, 2f
      # dup fat.buf fat.held? 0= if $E5 over c! then
      .word XT_DUP, XT_FATDOTBUF, XT_FATDOTHELDQ, XT_ZEROEQUAL, XT_DOCONDBRANCH, 2f, XT_DOLITERAL, 0xE5, XT_OVER, XT_CSTORE
2: 
    # then drop
    .word XT_DROP
    # loop ;
    .word XT_DOLOOP, 1b, XT_EXIT
END FATDOTTIDY
# ================================================================================
# 0 value fat.e                      \ fat.lpart: the entry
# ================================================================================
VALUE "fat.e", FATDOTE, 0x0
END FATDOTE
# ================================================================================
# 0 value fat.k                      \ ... the part number, from 1
# ================================================================================
VALUE "fat.k", FATDOTK, 0x0
END FATDOTK
# =================================================================================
# : fat.lpart ( c-addr u k e -- )   \ part k of the long name c-addr u into entry e
# =================================================================================
COLON "fat.lpart", FATDOTLPART /* ( c-addr u k e -- ) part k of the long name c-addr u into entry e */
    # to fat.e to fat.k
    .word XT_DOTO, XT_FATDOTE, XT_DOTO, XT_FATDOTK
    # fat.e fat.esz 0 fill $0F fat.e #11 + c! fat.ck fat.e #13 + c!
    .word XT_FATDOTE, XT_FATDOTESZ, XT_ZERO, XT_FILL, XT_DOLITERAL, 0xF, XT_FATDOTE, XT_DOLITERAL, 0xB, XT_PLUS, XT_CSTORE, XT_FATDOTCK, XT_FATDOTE, XT_DOLITERAL, 0xD, XT_PLUS, XT_CSTORE
    # fat.k over #12 + #13 / = if $40 else 0 then fat.k or fat.e c!
    .word XT_FATDOTK, XT_OVER, XT_DOLITERAL, 0xC, XT_PLUS, XT_DOLITERAL, 0xD, XT_SLASH, XT_EQUAL, XT_DOCONDBRANCH, 1f, XT_DOLITERAL, 0x40, XT_DOBRANCH, 2f
1:  .word XT_ZERO
2:  .word XT_FATDOTK, XT_OR, XT_FATDOTE, XT_CSTORE
    # #13 0 do
    .word XT_DOLITERAL, 0xD, XT_ZERO, XT_DODO
3: 
    # fat.k 1- #13 * i +
    .word XT_FATDOTK, XT_1MINUS, XT_DOLITERAL, 0xD, XT_STAR, XT_I, XT_PLUS
    # 2dup > if 2 pick + c@ else over = if 0 else $FFFF then then
    .word XT_2DUP, XT_GREATER, XT_DOCONDBRANCH, 4f, XT_TWO, XT_PICK, XT_PLUS, XT_CFETCH, XT_DOBRANCH, 5f
4:  .word XT_OVER, XT_EQUAL, XT_DOCONDBRANCH, 6f, XT_ZERO, XT_DOBRANCH, 5f
6:  .word XT_DOLITERAL, 0xFFFF
5: 
    # i fat.co fat.e + fat.w!
    .word XT_I, XT_FATDOTCO, XT_FATDOTE, XT_PLUS, XT_FATDOTWBANG
    # loop 2drop ;
    .word XT_DOLOOP, 3b, XT_2DROP, XT_EXIT
END FATDOTLPART
# =======================================================================================
# : fat.entry ( c n off -- )        \ fat.buf: the entry at off, fat.n83, start c, size n
# =======================================================================================
COLON "fat.entry", FATDOTENTRY /* ( c n off -- ) fat.buf: the entry at off, fat.n83, start c, size n */
    # fat.buf + >r
    .word XT_FATDOTBUF, XT_PLUS, XT_TO_R
    # r@ fat.esz 0 fill fat.n83 r@ #11 move
    .word XT_R_FETCH, XT_FATDOTESZ, XT_ZERO, XT_FILL, XT_FATDOTN83, XT_R_FETCH, XT_DOLITERAL, 0xB, XT_MOVE
    # $20 r@ #11 + c! fat.case r@ #12 + c!
    .word XT_DOLITERAL, 0x20, XT_R_FETCH, XT_DOLITERAL, 0xB, XT_PLUS, XT_CSTORE, XT_FATDOTCASE, XT_R_FETCH, XT_DOLITERAL, 0xC, XT_PLUS, XT_CSTORE
    # $21 r@ #16 + fat.w! $21 r@ #18 + fat.w! $21 r@ #24 + fat.w!
    .word XT_DOLITERAL, 0x21, XT_R_FETCH, XT_DOLITERAL, 0x10, XT_PLUS, XT_FATDOTWBANG, XT_DOLITERAL, 0x21, XT_R_FETCH, XT_DOLITERAL, 0x12, XT_PLUS, XT_FATDOTWBANG, XT_DOLITERAL, 0x21, XT_R_FETCH, XT_DOLITERAL, 0x18, XT_PLUS, XT_FATDOTWBANG
    # r@ #28 + fat.l! r> #26 + fat.w! ;
    .word XT_R_FETCH, XT_DOLITERAL, 0x1C, XT_PLUS, XT_FATDOTLBANG, XT_R_FROM, XT_DOLITERAL, 0x1A, XT_PLUS, XT_FATDOTWBANG, XT_EXIT
END FATDOTENTRY
# ================================================================================
# : fat.data! ( addr len c -- )     \ the data into clusters c ...
# ================================================================================
COLON "fat.data!", FATDOTDATABANG /* ( addr len c -- ) the data into clusters c ... */
    # fat.cl swap
    .word XT_FATDOTCL, XT_SWAP
    # begin dup while
1:  .word XT_DUP, XT_DOCONDBRANCH, 2f
    # over flash.erase
    .word XT_OVER, XT_FLASH_ERASE
    # >r 2dup r@ fat.sec min fat.prog
    .word XT_TO_R, XT_2DUP, XT_R_FETCH, XT_FATDOTSEC, XT_MIN, XT_FATDOTPROG
    # fat.sec + swap fat.sec + swap r> fat.sec - 0 max
    .word XT_FATDOTSEC, XT_PLUS, XT_SWAP, XT_FATDOTSEC, XT_PLUS, XT_SWAP, XT_R_FROM, XT_FATDOTSEC, XT_MINUS, XT_ZERO, XT_MAX
    # repeat drop 2drop ;
    .word XT_DOBRANCH, 1b
2:  .word XT_DROP, XT_2DROP, XT_EXIT
END FATDOTDATABANG
# ================================================================================
# : fat.write? ( -- )               \ abort unless the FAT can be written
# ================================================================================
COLON "fat.write?", FATDOTWRITEQ /* ( -- ) abort unless the FAT can be written */
    # fat.valid? 0= abort" fat: no FAT (fat.format)"
    .word XT_FATDOTVALIDQ, XT_ZEROEQUAL
    STRING "fat: no FAT (fat.format)"
    .word XT_QABORT
    # fat.mend
    .word XT_FATDOTMEND
    # fat.clean? 0= abort" fat: a file is not contiguous (fat.check; mend it on the PC)" ;
    .word XT_FATDOTCLEANQ, XT_ZEROEQUAL
    STRING "fat: a file is not contiguous (fat.check; mend it on the PC)"
    .word XT_QABORT, XT_EXIT
END FATDOTWRITEQ

# ================================================================================
# 0 value fat.nm                     \ fat.save: the name
# ================================================================================
VALUE "fat.nm", FATDOTNM, 0x0
END FATDOTNM
# ================================================================================
# 0 value fat.nu                     \ ... its length
# ================================================================================
VALUE "fat.nu", FATDOTNU, 0x0
END FATDOTNU
# ================================================================================
# 0 value fat.old                    \ ... offset of the old entry, -1 for none
# ================================================================================
VALUE "fat.old", FATDOTOLD, 0x0
END FATDOTOLD
# ================================================================================
# 0 value fat.np                     \ ... long-name parts, 0 for an 8.3 name
# ================================================================================
VALUE "fat.np", FATDOTNP, 0x0
END FATDOTNP
# ================================================================================
# : fat.name! ( c-addr u -- )       \ fat.save, fat.close: the name, its old entry
# ================================================================================
COLON "fat.name!", FATDOTNAMEBANG /* ( c-addr u -- ) fat.save, fat.close: the name, its old entry */
    # fat.write? 2dup fat.lname? 0= abort" fat: bad name"
    .word XT_FATDOTWRITEQ, XT_2DUP, XT_FATDOTLNAMEQ, XT_ZEROEQUAL
    STRING "fat: bad name"
    .word XT_QABORT
    # 2dup to fat.nu to fat.nm
    .word XT_2DUP, XT_DOTO, XT_FATDOTNU, XT_DOTO, XT_FATDOTNM
    # fat.find ?dup if fat.root - else -1 then to fat.old ;
    .word XT_FATDOTFIND, XT_QDUP, XT_DOCONDBRANCH, 1f, XT_FATDOTROOT, XT_MINUS, XT_DOBRANCH, 2f
1:  .word XT_MINUSONE
2:  .word XT_DOTO, XT_FATDOTOLD, XT_EXIT
END FATDOTNAMEBANG
# ================================================================================
# : fat.place ( len -- c )          \ a free run for len bytes; 0 for len 0
# ================================================================================
COLON "fat.place", FATDOTPLACE /* ( len -- c ) a free run for len bytes; 0 for len 0 */
    # dup fat.ncl fat.run
    .word XT_DUP, XT_FATDOTNCL, XT_FATDOTRUN
    # swap 0<> over 0= and abort" fat: no room" ;
    .word XT_SWAP, XT_NOTZEROEQUAL, XT_OVER, XT_ZEROEQUAL, XT_AND
    STRING "fat: no room"
    .word XT_QABORT, XT_EXIT
END FATDOTPLACE
# =====================================================================================
# : fat.dirent ( c len -- )         \ the entry of fat.name!'s name: start c, len bytes
# =====================================================================================
COLON "fat.dirent", FATDOTDIRENT /* ( c len -- ) the entry of fat.name!'s name: start c, len bytes */
    # fat.root fat.buf fat.sec move
    .word XT_FATDOTROOT, XT_FATDOTBUF, XT_FATDOTSEC, XT_MOVE
    # fat.old 0< 0= if fat.old fat.buf + fat.buf fat.drop then
    .word XT_FATDOTOLD, XT_ZEROLESS, XT_ZEROEQUAL, XT_DOCONDBRANCH, 1f, XT_FATDOTOLD, XT_FATDOTBUF, XT_PLUS, XT_FATDOTBUF, XT_FATDOTDROP
1: 
    # fat.nm fat.nu fat.8.3? if 0 else fat.nu #12 + #13 / then to fat.np
    .word XT_FATDOTNM, XT_FATDOTNU, XT_FATDOT8DOT3Q, XT_DOCONDBRANCH, 2f, XT_ZERO, XT_DOBRANCH, 3f
2:  .word XT_FATDOTNU, XT_DOLITERAL, 0xC, XT_PLUS, XT_DOLITERAL, 0xD, XT_SLASH
3:  .word XT_DOTO, XT_FATDOTNP
    # fat.np 1+ fat.run? fat.np fat.esz * +
    .word XT_FATDOTNP, XT_1PLUS, XT_FATDOTRUNQ, XT_FATDOTNP, XT_FATDOTESZ, XT_STAR, XT_PLUS
    # fat.np if
    .word XT_FATDOTNP, XT_DOCONDBRANCH, 4f
    # fat.nm fat.nu 2 pick fat.esz / fat.alias
    .word XT_FATDOTNM, XT_FATDOTNU, XT_TWO, XT_PICK, XT_FATDOTESZ, XT_SLASH, XT_FATDOTALIAS
    # fat.taken? abort" fat: alias in use"
    .word XT_FATDOTTAKENQ
    STRING "fat: alias in use"
    .word XT_QABORT
    # fat.n83 fat.sum83 to fat.ck
    .word XT_FATDOTN83, XT_FATDOTSUM83, XT_DOTO, XT_FATDOTCK
    # fat.np 0 do fat.nm fat.nu i 1+ 3 pick i 1+ fat.esz * - fat.buf + fat.lpart loop
    .word XT_FATDOTNP, XT_ZERO, XT_DODO
5:  .word XT_FATDOTNM, XT_FATDOTNU, XT_I, XT_1PLUS, XT_DOLITERAL, 0x3, XT_PICK, XT_I, XT_1PLUS, XT_FATDOTESZ, XT_STAR, XT_MINUS, XT_FATDOTBUF, XT_PLUS, XT_FATDOTLPART, XT_DOLOOP, 5b
    # then
4:  # fat.entry fat.tidy fat.commit ;
    .word XT_FATDOTENTRY, XT_FATDOTTIDY, XT_FATDOTCOMMIT, XT_EXIT
END FATDOTDIRENT
# ================================================================================
# : fat.save ( addr len c-addr u -- ) \ write or replace the FAT file c-addr u
# ================================================================================
COLON "fat.save", FATDOTSAVE /* ( addr len c-addr u -- ) write or replace the FAT file c-addr u */
    # fat.name! dup fat.place
    .word XT_FATDOTNAMEBANG, XT_DUP, XT_FATDOTPLACE
    # >r 2dup r@ fat.data! #10 fat.step
    .word XT_TO_R, XT_2DUP, XT_R_FETCH, XT_FATDOTDATABANG, XT_DOLITERAL, 0xA, XT_FATDOTSTEP
    # nip r> swap fat.dirent ;
    .word XT_NIP, XT_R_FROM, XT_SWAP, XT_FATDOTDIRENT, XT_EXIT
END FATDOTSAVE
# ================================================================================
# : fat.delete ( c-addr u -- )      \ delete the FAT file c-addr u
# ================================================================================
COLON "fat.delete", FATDOTDELETE /* ( c-addr u -- ) delete the FAT file c-addr u */
    # fat.write? fat.find ?dup 0= if #-38 throw then
    .word XT_FATDOTWRITEQ, XT_FATDOTFIND, XT_QDUP, XT_ZEROEQUAL, XT_DOCONDBRANCH, 1f, XT_DOLITERAL, 0xFFFFFFDA, XT_THROW
1: 
    # fat.root fat.buf fat.sec move
    .word XT_FATDOTROOT, XT_FATDOTBUF, XT_FATDOTSEC, XT_MOVE
    # fat.root - fat.buf + fat.buf fat.drop fat.tidy fat.commit ;
    .word XT_FATDOTROOT, XT_MINUS, XT_FATDOTBUF, XT_PLUS, XT_FATDOTBUF, XT_FATDOTDROP, XT_FATDOTTIDY, XT_FATDOTCOMMIT, XT_EXIT
END FATDOTDELETE
# =================================================================================
# : fat.format ( -- )               \ an empty FAT in the area (its files are lost)
# =================================================================================
COLON "fat.format", FATDOTFORMAT /* ( -- ) an empty FAT in the area (its files are lost) */
    # 1 fat.s flash.erase 2 fat.s flash.erase
    .word XT_ONE, XT_FATDOTS, XT_FLASH_ERASE, XT_TWO, XT_FATDOTS, XT_FLASH_ERASE
    # fat.buf fat.sec 0 fill fat.buf fat.root fat.put
    .word XT_FATDOTBUF, XT_FATDOTSEC, XT_ZERO, XT_FILL, XT_FATDOTBUF, XT_FATDOTROOT, XT_FATDOTPUT
    # $FF0 0 fat.ent! $FFF 1 fat.ent! fat.buf fat.fat fat.put
    .word XT_DOLITERAL, 0xFF0, XT_ZERO, XT_FATDOTENTBANG, XT_DOLITERAL, 0xFFF, XT_ONE, XT_FATDOTENTBANG, XT_FATDOTBUF, XT_FATDOTFAT, XT_FATDOTPUT
    # fat.buf fat.sec 0 fill
    .word XT_FATDOTBUF, XT_FATDOTSEC, XT_ZERO, XT_FILL
    # $EB fat.buf c! $3C fat.buf 1+ c! $90 fat.buf 2 + c!
    .word XT_DOLITERAL, 0xEB, XT_FATDOTBUF, XT_CSTORE, XT_DOLITERAL, 0x3C, XT_FATDOTBUF, XT_1PLUS, XT_CSTORE, XT_DOLITERAL, 0x90, XT_FATDOTBUF, XT_TWO, XT_PLUS, XT_CSTORE
    # fat.buf 3 + 8 bl fill s" AMFORTH" fat.buf 3 + swap move
    .word XT_FATDOTBUF, XT_DOLITERAL, 0x3, XT_PLUS, XT_DOLITERAL, 0x8, XT_BL, XT_FILL
    STRING "AMFORTH"
    .word XT_FATDOTBUF, XT_DOLITERAL, 0x3, XT_PLUS, XT_SWAP, XT_MOVE
    # fat.sec fat.buf #11 + fat.w! 1 fat.buf #13 + c! 3 fat.buf #14 + fat.w!
    .word XT_FATDOTSEC, XT_FATDOTBUF, XT_DOLITERAL, 0xB, XT_PLUS, XT_FATDOTWBANG, XT_ONE, XT_FATDOTBUF, XT_DOLITERAL, 0xD, XT_PLUS, XT_CSTORE, XT_DOLITERAL, 0x3, XT_FATDOTBUF, XT_DOLITERAL, 0xE, XT_PLUS, XT_FATDOTWBANG
    # 1 fat.buf #16 + c! fat.ents fat.buf #17 + fat.w! fat.n fat.buf #19 + fat.w!
    .word XT_ONE, XT_FATDOTBUF, XT_DOLITERAL, 0x10, XT_PLUS, XT_CSTORE, XT_FATDOTENTS, XT_FATDOTBUF, XT_DOLITERAL, 0x11, XT_PLUS, XT_FATDOTWBANG, XT_FATDOTN, XT_FATDOTBUF, XT_DOLITERAL, 0x13, XT_PLUS, XT_FATDOTWBANG
    # $F0 fat.buf #21 + c! 1 fat.buf #22 + fat.w! fat.n fat.buf #24 + fat.w!
    .word XT_DOLITERAL, 0xF0, XT_FATDOTBUF, XT_DOLITERAL, 0x15, XT_PLUS, XT_CSTORE, XT_ONE, XT_FATDOTBUF, XT_DOLITERAL, 0x16, XT_PLUS, XT_FATDOTWBANG, XT_FATDOTN, XT_FATDOTBUF, XT_DOLITERAL, 0x18, XT_PLUS, XT_FATDOTWBANG
    # 1 fat.buf #26 + fat.w! $29 fat.buf #38 + c!
    .word XT_ONE, XT_FATDOTBUF, XT_DOLITERAL, 0x1A, XT_PLUS, XT_FATDOTWBANG, XT_DOLITERAL, 0x29, XT_FATDOTBUF, XT_DOLITERAL, 0x26, XT_PLUS, XT_CSTORE
    # fat.buf #43 + #19 bl fill               \ label and type, blank padded
    .word XT_FATDOTBUF, XT_DOLITERAL, 0x2B, XT_PLUS, XT_DOLITERAL, 0x13, XT_BL, XT_FILL
    # s" NO NAME" fat.buf #43 + swap move s" FAT12" fat.buf #54 + swap move
    STRING "NO NAME"
    .word XT_FATDOTBUF, XT_DOLITERAL, 0x2B, XT_PLUS, XT_SWAP, XT_MOVE
    STRING "FAT12"
    .word XT_FATDOTBUF, XT_DOLITERAL, 0x36, XT_PLUS, XT_SWAP, XT_MOVE
    # $AA55 fat.buf #510 + fat.w!
    .word XT_DOLITERAL, 0xAA55, XT_FATDOTBUF, XT_DOLITERAL, 0x1FE, XT_PLUS, XT_FATDOTWBANG
    # fat.buf fat.boot fat.put ;
    .word XT_FATDOTBUF, XT_FATDOTBOOT, XT_FATDOTPUT, XT_EXIT
END FATDOTFORMAT

# ================================================================================
# 0 value fat.nf                     \ fat.check: files
# ================================================================================
VALUE "fat.nf", FATDOTNF, 0x0
END FATDOTNF
# ================================================================================
# 0 value fat.nx                     \ ... not contiguous
# ================================================================================
VALUE "fat.nx", FATDOTNX, 0x0
END FATDOTNX
# ================================================================================
# 0 value fat.nn                     \ ... with a long name
# ================================================================================
VALUE "fat.nn", FATDOTNN, 0x0
END FATDOTNN
# ================================================================================
# 0 value fat.no                     \ ... long-name entries of no file
# ================================================================================
VALUE "fat.no", FATDOTNO, 0x0
END FATDOTNO
# ================================================================================
# : fat.count ( h -- )              \ fat.check: entry h counted
# ================================================================================
COLON "fat.count", FATDOTCOUNT /* ( h -- ) fat.check: entry h counted */
    # dup fat.used? if
    .word XT_DUP, XT_FATDOTUSEDQ, XT_DOCONDBRANCH, 1f
    # dup fat.ok? if fat.nf 1+ to fat.nf else fat.nx 1+ to fat.nx then
    .word XT_DUP, XT_FATDOTOKQ, XT_DOCONDBRANCH, 2f, XT_FATDOTNF, XT_1PLUS, XT_DOTO, XT_FATDOTNF, XT_DOBRANCH, 3f
2:  .word XT_FATDOTNX, XT_1PLUS, XT_DOTO, XT_FATDOTNX
3: 
    # dup fat.root fat.parts if fat.nn 1+ to fat.nn then
    .word XT_DUP, XT_FATDOTROOT, XT_FATDOTPARTS, XT_DOCONDBRANCH, 1f, XT_FATDOTNN, XT_1PLUS, XT_DOTO, XT_FATDOTNN
1: 
    # then
    # dup #11 + c@ $0F = over c@ $E5 <> and if
    .word XT_DUP, XT_DOLITERAL, 0xB, XT_PLUS, XT_CFETCH, XT_DOLITERAL, 0xF, XT_EQUAL, XT_OVER, XT_CFETCH, XT_DOLITERAL, 0xE5, XT_NOTEQUAL, XT_AND, XT_DOCONDBRANCH, 4f
    # dup fat.root fat.held? 0= if fat.no 1+ to fat.no then
    .word XT_DUP, XT_FATDOTROOT, XT_FATDOTHELDQ, XT_ZEROEQUAL, XT_DOCONDBRANCH, 4f, XT_FATDOTNO, XT_1PLUS, XT_DOTO, XT_FATDOTNO
4: 
    # then drop ;
    .word XT_DROP, XT_EXIT
END FATDOTCOUNT
# ================================================================================
# : fat.check ( -- )                \ report on the FAT area
# ================================================================================
COLON "fat.check", FATDOTCHECK /* ( -- ) report on the FAT area */
    # fat.valid? 0= if ." FAT: none (fat.format)" cr exit then
    .word XT_FATDOTVALIDQ, XT_ZEROEQUAL, XT_DOCONDBRANCH, 1f
    STRING "FAT: none (fat.format)"
    .word XT_TYPE, XT_CR, XT_FINISH
1: 
    # 0 to fat.nf 0 to fat.nx 0 to fat.nn 0 to fat.no
    .word XT_ZERO, XT_DOTO, XT_FATDOTNF, XT_ZERO, XT_DOTO, XT_FATDOTNX, XT_ZERO, XT_DOTO, XT_FATDOTNN, XT_ZERO, XT_DOTO, XT_FATDOTNO
    # fat.root begin dup fat.end? 0= while dup fat.count fat.esz + repeat drop
    .word XT_FATDOTROOT
2:  .word XT_DUP, XT_FATDOTENDQ, XT_ZEROEQUAL, XT_DOCONDBRANCH, 3f, XT_DUP, XT_FATDOTCOUNT, XT_FATDOTESZ, XT_PLUS, XT_DOBRANCH, 2b
3:  .word XT_DROP
    # ." FAT: " fat.nf u. ." files, " fat.nn u. ." long names"
    STRING "FAT: "
    .word XT_TYPE, XT_FATDOTNF, XT_UDOT
    STRING "files, "
    .word XT_TYPE, XT_FATDOTNN, XT_UDOT
    STRING "long names"
    .word XT_TYPE
    # fat.nx ?dup if ." , " u. ." not contiguous (unused)" then
    .word XT_FATDOTNX, XT_QDUP, XT_DOCONDBRANCH, 4f
    STRING ", "
    .word XT_TYPE, XT_UDOT
    STRING "not contiguous (unused)"
    .word XT_TYPE
4: 
    # fat.no ?dup if ." , " u. ." orphan long-name entries" then
    .word XT_FATDOTNO, XT_QDUP, XT_DOCONDBRANCH, 5f
    STRING ", "
    .word XT_TYPE, XT_UDOT
    STRING "orphan long-name entries"
    .word XT_TYPE
5: 
    # ." , " fat.total u. ." bytes free, largest run " fat.free u. cr ;
    STRING ", "
    .word XT_TYPE, XT_FATDOTTOTAL, XT_UDOT
    STRING "bytes free, largest run "
    .word XT_TYPE, XT_FATDOTFREE, XT_UDOT, XT_CR, XT_EXIT
END FATDOTCHECK

# ================================================================================
# : fat.2 ( n -- ) 0 <# # # #> type ;
# ================================================================================
COLON "fat.2", FATDOT2
.word XT_ZERO, XT_L_SHARP, XT_SHARP, XT_SHARP, XT_SHARP_G, XT_TYPE, XT_EXIT
END FATDOT2
# ================================================================================
# : fat.when ( h -- )               \ write date and time: yyyy-mm-dd hh:mm
# ================================================================================
COLON "fat.when", FATDOTWHEN /* ( h -- ) write date and time: yyyy-mm-dd hh:mm */
    # dup #24 + fat.w@
    .word XT_DUP, XT_DOLITERAL, 0x18, XT_PLUS, XT_FATDOTWAT
    # dup 9 rshift #1980 + 0 <# # # # # #> type [char] - emit
    .word XT_DUP, XT_DOLITERAL, 0x9, XT_RSHIFT, XT_DOLITERAL, 0x7BC, XT_PLUS, XT_ZERO, XT_L_SHARP, XT_SHARP, XT_SHARP, XT_SHARP, XT_SHARP, XT_SHARP_G, XT_TYPE, XT_DOLITERAL, 0x2D, XT_EMIT
    # dup 5 rshift $F and fat.2 [char] - emit $1F and fat.2 space
    .word XT_DUP, XT_DOLITERAL, 0x5, XT_RSHIFT, XT_DOLITERAL, 0xF, XT_AND, XT_FATDOT2, XT_DOLITERAL, 0x2D, XT_EMIT, XT_DOLITERAL, 0x1F, XT_AND, XT_FATDOT2, XT_SPACE
    # #22 + fat.w@ dup #11 rshift fat.2 [char] : emit 5 rshift $3F and fat.2 ;
    .word XT_DOLITERAL, 0x16, XT_PLUS, XT_FATDOTWAT, XT_DUP, XT_DOLITERAL, 0xB, XT_RSHIFT, XT_FATDOT2, XT_DOLITERAL, 0x3A, XT_EMIT, XT_DOLITERAL, 0x5, XT_RSHIFT, XT_DOLITERAL, 0x3F, XT_AND, XT_FATDOT2, XT_EXIT
END FATDOTWHEN
# ================================================================================
# : fat.slots ( -- n )              \ root directory entries free
# ================================================================================
COLON "fat.slots", FATDOTSLOTS /* ( -- n ) root directory entries free */
    # fat.valid? 0= if 0 exit then
    .word XT_FATDOTVALIDQ, XT_ZEROEQUAL, XT_DOCONDBRANCH, 1f, XT_ZERO, XT_FINISH
1: 
    # 0 fat.ents 0 do fat.root i fat.esz * + c@ dup 0= swap $E5 = or if 1+ then loop ;
    .word XT_ZERO, XT_FATDOTENTS, XT_ZERO, XT_DODO
2:  .word XT_FATDOTROOT, XT_I, XT_FATDOTESZ, XT_STAR, XT_PLUS, XT_CFETCH, XT_DUP, XT_ZEROEQUAL, XT_SWAP, XT_DOLITERAL, 0xE5, XT_EQUAL, XT_OR, XT_DOCONDBRANCH, 3f, XT_1PLUS
3:  .word XT_DOLOOP, 2b, XT_EXIT
END FATDOTSLOTS
# ================================================================================
# 0 value fat.dn                     \ fat.dir: files listed
# ================================================================================
VALUE "fat.dn", FATDOTDN, 0x0
END FATDOTDN
# ================================================================================
# 0 value fat.db                     \ ... their bytes
# ================================================================================
VALUE "fat.db", FATDOTDB, 0x0
END FATDOTDB
# ====================================================================================
# : fat.dir ( -- )                  \ the FAT files: size, date, time, name; a summary
# ====================================================================================
COLON "fat.dir", FATDOTDIR /* ( -- ) the FAT files: size, date, time, name; a summary */
    # base @ >r decimal 0 to fat.dn 0 to fat.db
    .word XT_BASE, XT_FETCH, XT_TO_R, XT_DECIMAL, XT_ZERO, XT_DOTO, XT_FATDOTDN, XT_ZERO, XT_DOTO, XT_FATDOTDB
    # fat.first
    .word XT_FATDOTFIRST
    # begin ?dup while
1:  .word XT_QDUP, XT_DOCONDBRANCH, 2f
    # dup fat.name drop c@ [char] . <> if          \ names starting with . hidden
    .word XT_DUP, XT_FATDOTNAME, XT_DROP, XT_CFETCH, XT_DOLITERAL, 0x2E, XT_NOTEQUAL, XT_DOCONDBRANCH, 3f
      # dup fat.size dup #8 u.r space fat.db + to fat.db fat.dn 1+ to fat.dn
      .word XT_DUP, XT_FATDOTSIZE, XT_DUP, XT_DOLITERAL, 0x8, XT_UDOTR, XT_SPACE, XT_FATDOTDB, XT_PLUS, XT_DOTO, XT_FATDOTDB, XT_FATDOTDN, XT_1PLUS, XT_DOTO, XT_FATDOTDN
      # dup fat.when space dup fat.name type cr
      .word XT_DUP, XT_FATDOTWHEN, XT_SPACE, XT_DUP, XT_FATDOTNAME, XT_TYPE, XT_CR
    # then fat.next
3:  .word XT_FATDOTNEXT
    # repeat cr
    .word XT_DOBRANCH, 1b
2:  .word XT_CR
    # fat.dn #8 u.r ."  files " fat.db #12 u.r ."  bytes" cr
    .word XT_FATDOTDN, XT_DOLITERAL, 0x8, XT_UDOTR
    STRING " files "
    .word XT_TYPE, XT_FATDOTDB, XT_DOLITERAL, 0xC, XT_UDOTR
    STRING " bytes"
    .word XT_TYPE, XT_CR
    # fat.total #8 u.r ."  bytes free, largest run " fat.free 0 u.r cr
    .word XT_FATDOTTOTAL, XT_DOLITERAL, 0x8, XT_UDOTR
    STRING " bytes free, largest run "
    .word XT_TYPE, XT_FATDOTFREE, XT_ZERO, XT_UDOTR, XT_CR
    # fat.slots #8 u.r ."  directory entries free of " fat.ents 0 u.r cr
    .word XT_FATDOTSLOTS, XT_DOLITERAL, 0x8, XT_UDOTR
    STRING " directory entries free of "
    .word XT_TYPE, XT_FATDOTENTS, XT_ZERO, XT_UDOTR, XT_CR
    # r> base ! ;
    .word XT_R_FROM, XT_BASE, XT_STORE, XT_EXIT
END FATDOTDIR

# --- streamed in over the console (#fsappend: fs.open fs.h, fs.close) ---

# ================================================================================
# #256 buffer: fat.sb                \ the bytes not yet programmed
# ================================================================================
NVARIABLE "fat.sb", FATDOTSB, 64
/*
   len s" name" fat.open, then fat.h, <hex> per line, then fat.close. The
   data goes to a free run, erased at fat.open, through a 256-byte RAM
   buffer (one flash.program each); the directory entry comes last, in one
   journaled commit (old file of the name replaced), so a cut or a
   fat.recover leaves the directory as it was and the run free.
*/
END FATDOTSB
# ================================================================================
# #260 buffer: fat.sname             \ the name (s" at the prompt is not kept)
# ================================================================================
NVARIABLE "fat.sname", FATDOTSNAME, 65
END FATDOTSNAME
# ================================================================================
# 0 value fat.snu                    \ ... its length
# ================================================================================
VALUE "fat.snu", FATDOTSNU, 0x0
END FATDOTSNU
# ================================================================================
# 0 value fat.son                    \ a file is open
# ================================================================================
VALUE "fat.son", FATDOTSON, 0x0
END FATDOTSON
# ================================================================================
# 0 value fat.sc                     \ ... its first cluster
# ================================================================================
VALUE "fat.sc", FATDOTSC, 0x0
END FATDOTSC
# ================================================================================
# 0 value fat.slen                   \ ... its length
# ================================================================================
VALUE "fat.slen", FATDOTSLEN, 0x0
END FATDOTSLEN
# ================================================================================
# 0 value fat.sleft                  \ ... bytes still to come
# ================================================================================
VALUE "fat.sleft", FATDOTSLEFT, 0x0
END FATDOTSLEFT
# ================================================================================
# 0 value fat.sdst                   \ ... where fat.sb goes
# ================================================================================
VALUE "fat.sdst", FATDOTSDST, 0x0
END FATDOTSDST
# ================================================================================
# 0 value fat.sbn                    \ ... bytes in fat.sb
# ================================================================================
VALUE "fat.sbn", FATDOTSBN, 0x0
END FATDOTSBN
# ================================================================================
# : fat.hex ( c -- n )              \ value of the hex digit c
# ================================================================================
COLON "fat.hex", FATDOTHEX /* ( c -- n ) value of the hex digit c */
    # base @ >r hex digit? r> base ! 0= abort" fat: bad hex digit" ;
    .word XT_BASE, XT_FETCH, XT_TO_R, XT_HEX, XT_DIGITQ, XT_R_FROM, XT_BASE, XT_STORE, XT_ZEROEQUAL
    STRING "fat: bad hex digit"
    .word XT_QABORT, XT_EXIT
END FATDOTHEX
# ================================================================================
# : fat.sflush ( -- )               \ fat.sb to flash
# ================================================================================
COLON "fat.sflush", FATDOTSFLUSH /* ( -- ) fat.sb to flash */
    # fat.sbn if
    .word XT_FATDOTSBN, XT_DOCONDBRANCH, 1f
    # fat.sb fat.sdst fat.sbn flash.program
    .word XT_FATDOTSB, XT_FATDOTSDST, XT_FATDOTSBN, XT_FLASHDOTPROGRAM
    # fat.sdst fat.sbn + to fat.sdst 0 to fat.sbn
    .word XT_FATDOTSDST, XT_FATDOTSBN, XT_PLUS, XT_DOTO, XT_FATDOTSDST, XT_ZERO, XT_DOTO, XT_FATDOTSBN
    # then ;
1:  .word XT_EXIT
END FATDOTSFLUSH
# ================================================================================
# : fat.sput ( c -- )               \ one byte into fat.sb
# ================================================================================
COLON "fat.sput", FATDOTSPUT /* ( c -- ) one byte into fat.sb */
    # fat.sb fat.sbn + c! fat.sbn 1+ to fat.sbn
    .word XT_FATDOTSB, XT_FATDOTSBN, XT_PLUS, XT_CSTORE, XT_FATDOTSBN, XT_1PLUS, XT_DOTO, XT_FATDOTSBN
    # fat.sbn #256 = if fat.sflush then ;
    .word XT_FATDOTSBN, XT_DOLITERAL, 0x100, XT_EQUAL, XT_DOCONDBRANCH, 1f, XT_FATDOTSFLUSH
1:  .word XT_EXIT
END FATDOTSPUT
# ================================================================================
# : fat.open ( len c-addr u -- )    \ start the FAT file c-addr u of len bytes
# ================================================================================
COLON "fat.open", FATDOTOPEN /* ( len c-addr u -- ) start the FAT file c-addr u of len bytes */
    # fat.son abort" fat: append already open"
    .word XT_FATDOTSON
    STRING "fat: append already open"
    .word XT_QABORT
    # fat.write? 2dup fat.lname? 0= abort" fat: bad name"
    .word XT_FATDOTWRITEQ, XT_2DUP, XT_FATDOTLNAMEQ, XT_ZEROEQUAL
    STRING "fat: bad name"
    .word XT_QABORT
    # dup to fat.snu fat.sname swap move
    .word XT_DUP, XT_DOTO, XT_FATDOTSNU, XT_FATDOTSNAME, XT_SWAP, XT_MOVE
    # dup fat.place dup to fat.sc fat.cl to fat.sdst
    .word XT_DUP, XT_FATDOTPLACE, XT_DUP, XT_DOTO, XT_FATDOTSC, XT_FATDOTCL, XT_DOTO, XT_FATDOTSDST
    # dup to fat.slen to fat.sleft 0 to fat.sbn
    .word XT_DUP, XT_DOTO, XT_FATDOTSLEN, XT_DOTO, XT_FATDOTSLEFT, XT_ZERO, XT_DOTO, XT_FATDOTSBN
    # fat.slen fat.ncl 0 ?do fat.sc i + fat.cl flash.erase loop
    .word XT_FATDOTSLEN, XT_FATDOTNCL, XT_ZERO, XT_QDOCHECK, XT_DOCONDBRANCH, 1f, XT_DODO
2:  .word XT_FATDOTSC, XT_I, XT_PLUS, XT_FATDOTCL, XT_FLASH_ERASE, XT_DOLOOP, 2b
1: 
    # true to fat.son ;
    .word XT_TRUE, XT_DOTO, XT_FATDOTSON, XT_EXIT
END FATDOTOPEN
# ================================================================================
# : fat.h, ( "hex" -- )             \ the next bytes, as hex digits (2 a byte)
# ================================================================================
COLON "fat.h,", FATDOTHCOMMA /* ( "hex" -- ) the next bytes, as hex digits (2 a byte) */
    # fat.son 0= abort" fat: no append open"
    .word XT_FATDOTSON, XT_ZEROEQUAL
    STRING "fat: no append open"
    .word XT_QABORT
    # parse-name dup 1 and abort" fat: odd number of hex digits"
    .word XT_PARSENAME, XT_DUP, XT_ONE, XT_AND
    STRING "fat: odd number of hex digits"
    .word XT_QABORT
    # 2/ dup fat.sleft u> abort" fat: more data than announced"
    .word XT_2SLASH, XT_DUP, XT_FATDOTSLEFT, XT_UGREATER
    STRING "fat: more data than announced"
    .word XT_QABORT
    # dup fat.sleft swap - to fat.sleft
    .word XT_DUP, XT_FATDOTSLEFT, XT_SWAP, XT_MINUS, XT_DOTO, XT_FATDOTSLEFT
    # 0 ?do dup i 2* + c@ fat.hex 4 lshift over i 2* + 1+ c@ fat.hex or fat.sput loop
    .word XT_ZERO, XT_QDOCHECK, XT_DOCONDBRANCH, 1f, XT_DODO
2:  .word XT_DUP, XT_I, XT_2STAR, XT_PLUS, XT_CFETCH, XT_FATDOTHEX, XT_FOUR, XT_LSHIFT, XT_OVER, XT_I, XT_2STAR, XT_PLUS, XT_1PLUS, XT_CFETCH, XT_FATDOTHEX, XT_OR, XT_FATDOTSPUT, XT_DOLOOP, 2b
1: 
    # drop ;
    .word XT_DROP, XT_EXIT
END FATDOTHCOMMA
# ================================================================================
# : fat.close ( -- )                \ the rest to flash, then the directory entry
# ================================================================================
COLON "fat.close", FATDOTCLOSE /* ( -- ) the rest to flash, then the directory entry */
    # fat.son 0= abort" fat: no append open"
    .word XT_FATDOTSON, XT_ZEROEQUAL
    STRING "fat: no append open"
    .word XT_QABORT
    # fat.sleft abort" fat: data missing"
    .word XT_FATDOTSLEFT
    STRING "fat: data missing"
    .word XT_QABORT
    # fat.sflush false to fat.son
    .word XT_FATDOTSFLUSH, XT_FALSE, XT_DOTO, XT_FATDOTSON
    # fat.sname fat.snu fat.name! fat.sc fat.slen fat.dirent ;
    .word XT_FATDOTSNAME, XT_FATDOTSNU, XT_FATDOTNAMEBANG, XT_FATDOTSC, XT_FATDOTSLEN, XT_FATDOTDIRENT, XT_EXIT
END FATDOTCLOSE
# ================================================================================
# : fat.recover ( -- ) false to fat.son 0 to fat.sbn ;   \ forget the open file
# ================================================================================
COLON "fat.recover", FATDOTRECOVER
.word XT_FALSE, XT_DOTO, XT_FATDOTSON, XT_ZERO, XT_DOTO, XT_FATDOTSBN, XT_EXIT
END FATDOTRECOVER

# --- tar + FAT under the fs hooks ---

# ================================================================================
# : fat.tar? ( h -- f ) fs.start fs.end within ;   \ a tar header, not a FAT entry
# ================================================================================
COLON "fat.tar?", FATDOTTARQ
.word XT_FS_START, XT_FS_END, XT_WITHIN, XT_EXIT
END FATDOTTARQ
# ================================================================================
# : fat+first ( -- h | 0 ) tar.first ?dup if exit then fat.first ;
# ================================================================================
COLON "fat+first", FATPLUSFIRST
.word XT_TARDOTFIRST, XT_QDUP, XT_DOCONDBRANCH, 1f, XT_FINISH
1: .word XT_FATDOTFIRST, XT_EXIT
END FATPLUSFIRST
# ================================================================================
# : fat+next ( h -- h' | 0 )
# ================================================================================
COLON "fat+next", FATPLUSNEXT
    # dup fat.tar? if tar.next ?dup 0= if fat.first then exit then fat.next ;
    .word XT_DUP, XT_FATDOTTARQ, XT_DOCONDBRANCH, 1f, XT_TARDOTNEXT, XT_QDUP, XT_ZEROEQUAL, XT_DOCONDBRANCH, 2f, XT_FATDOTFIRST
2:  .word XT_FINISH
1:  .word XT_FATDOTNEXT, XT_EXIT
END FATPLUSNEXT
# ================================================================================
# : fat+name ( h -- c-addr u ) dup fat.tar? if tar.name else fat.name then ;
# ================================================================================
COLON "fat+name", FATPLUSNAME
.word XT_DUP, XT_FATDOTTARQ, XT_DOCONDBRANCH, 1f, XT_TARDOTNAME, XT_DOBRANCH, 2f
1: .word XT_FATDOTNAME
2: .word XT_EXIT
END FATPLUSNAME
# ================================================================================
# : fat+data ( h -- addr len ) dup fat.tar? if tar.data else fat.data then ;
# ================================================================================
COLON "fat+data", FATPLUSDATA
.word XT_DUP, XT_FATDOTTARQ, XT_DOCONDBRANCH, 1f, XT_TARDOTDATA, XT_DOBRANCH, 2f
1: .word XT_FATDOTDATA
2: .word XT_EXIT
END FATPLUSDATA
# ================================================================================
# : fat+check ( -- ) tar.check fat.check ;
# ================================================================================
COLON "fat+check", FATPLUSCHECK
.word XT_TARDOTCHECK, XT_FATDOTCHECK, XT_EXIT
END FATPLUSCHECK
# ====================================================================================
# : fat+add ( addr len c-addr u -- ) \ to the FAT; a whiteout of a FAT file deletes it
# ====================================================================================
COLON "fat+add", FATPLUSADD /* ( addr len c-addr u -- ) to the FAT; a whiteout of a FAT file deletes it */
    # dup 4 > if over 4 fs.wh compare 0= if
    .word XT_DUP, XT_FOUR, XT_GREATER, XT_DOCONDBRANCH, 1f, XT_OVER, XT_FOUR, XT_FSDOTWH, XT_COMPARE, XT_ZEROEQUAL, XT_DOCONDBRANCH, 1f
    # 2dup 4 /string fat.find if 4 /string fat.delete 2drop exit then
    .word XT_2DUP, XT_FOUR, XT_SLASHSTRING, XT_FATDOTFIND, XT_DOCONDBRANCH, 2f, XT_FOUR, XT_SLASHSTRING, XT_FATDOTDELETE, XT_2DROP, XT_FINISH
2: 
    # tar.add exit
    .word XT_TARDOTADD, XT_FINISH
    # then then fat.save ;
1:  .word XT_FATDOTSAVE, XT_EXIT
END FATPLUSADD

# ================================================================================
# #260 buffer: fat.lb                \ fat+dir: the name, out of fat.nb's way
# ================================================================================
NVARIABLE "fat.lb", FATDOTLB, 65
END FATDOTLB
# ================================================================================
# : fat+dir ( -- )                  \ fs.dir on tar + FAT: fs.list passes fs.name
# ================================================================================
COLON "fat+dir", FATPLUSDIR /* ( -- ) fs.dir on tar + FAT: fs.list passes fs.name */
    # fs.first                        \ to fs.find, which overwrites fat.nb (snag 42)
    .word XT_FSDOTFIRST
    # begin ?dup while
1:  .word XT_QDUP, XT_DOCONDBRANCH, 2f
    # dup fs.name dup >r fat.lb swap move
    .word XT_DUP, XT_FSDOTNAME, XT_DUP, XT_TO_R, XT_FATDOTLB, XT_SWAP, XT_MOVE
    # fat.lb c@ [char] . <> if
    .word XT_FATDOTLB, XT_CFETCH, XT_DOLITERAL, 0x2E, XT_NOTEQUAL, XT_DOCONDBRANCH, 3f
      # fat.lb r@ fs.find over = if dup fs.data nip #8 u.r space fat.lb r@ type cr then
      .word XT_FATDOTLB, XT_R_FETCH, XT_FSDOTFIND, XT_OVER, XT_EQUAL, XT_DOCONDBRANCH, 3f, XT_DUP, XT_FSDOTDATA, XT_NIP, XT_DOLITERAL, 0x8, XT_UDOTR, XT_SPACE, XT_FATDOTLB, XT_R_FETCH, XT_TYPE, XT_CR
3: 
    # then r> drop
    .word XT_R_FROM, XT_DROP
    # fs.next
    .word XT_FSDOTNEXT
    # repeat ;
    .word XT_DOBRANCH, 1b
2:  .word XT_EXIT
END FATPLUSDIR
# =====================================================================================
# : fs.use-tar+fat ( -- )           \ the fs words on tar + FAT (fs.use-fat: FAT alone)
# =====================================================================================
COLON "fs.use-tar+fat", FSDOTUSEMINUSTARPLUSFAT /* ( -- ) the fs words on tar + FAT (fs.use-fat: FAT alone) */
    # fat.mend
    .word XT_FATDOTMEND
    # ['] fat+dir is fs.dir
    .word XT_DOXLITERAL, XT_FATPLUSDIR, XT_DOXLITERAL, XT_FSDOTDIR, XT_DEFER_STORE
    # ['] tar.valid? is fs.valid?
    .word XT_DOXLITERAL, XT_TARDOTVALIDQ, XT_DOXLITERAL, XT_FSDOTVALIDQ, XT_DEFER_STORE
    # ['] fat+first is fs.first
    .word XT_DOXLITERAL, XT_FATPLUSFIRST, XT_DOXLITERAL, XT_FSDOTFIRST, XT_DEFER_STORE
    # ['] fat+next is fs.next
    .word XT_DOXLITERAL, XT_FATPLUSNEXT, XT_DOXLITERAL, XT_FSDOTNEXT, XT_DEFER_STORE
    # ['] fat+name is fs.name
    .word XT_DOXLITERAL, XT_FATPLUSNAME, XT_DOXLITERAL, XT_FSDOTNAME, XT_DEFER_STORE
    # ['] fat+data is fs.data
    .word XT_DOXLITERAL, XT_FATPLUSDATA, XT_DOXLITERAL, XT_FSDOTDATA, XT_DEFER_STORE
    # ['] fat+add is fs.add
    .word XT_DOXLITERAL, XT_FATPLUSADD, XT_DOXLITERAL, XT_FSDOTADD, XT_DEFER_STORE
    # ['] tar.format is fs.format
    .word XT_DOXLITERAL, XT_TARDOTFORMAT, XT_DOXLITERAL, XT_FSDOTFORMAT, XT_DEFER_STORE
    # ['] fat.free is fs.free
    .word XT_DOXLITERAL, XT_FATDOTFREE, XT_DOXLITERAL, XT_FSDOTFREE, XT_DEFER_STORE
    # ['] tar.bad? is fs.bad
    .word XT_DOXLITERAL, XT_TARDOTBADQ, XT_DOXLITERAL, XT_FSDOTBAD, XT_DEFER_STORE
    # ['] fat+check is fs.check
    .word XT_DOXLITERAL, XT_FATPLUSCHECK, XT_DOXLITERAL, XT_FSDOTCHECK, XT_DEFER_STORE
    # ['] fat.open is fs.open
    .word XT_DOXLITERAL, XT_FATDOTOPEN, XT_DOXLITERAL, XT_FSDOTOPEN, XT_DEFER_STORE
    # ['] fat.h, is fs.h,
    .word XT_DOXLITERAL, XT_FATDOTHCOMMA, XT_DOXLITERAL, XT_FSDOTHCOMMA, XT_DEFER_STORE
    # ['] fat.close is fs.close
    .word XT_DOXLITERAL, XT_FATDOTCLOSE, XT_DOXLITERAL, XT_FSDOTCLOSE, XT_DEFER_STORE
    # ['] fat.recover is fs.recover ;
    .word XT_DOXLITERAL, XT_FATDOTRECOVER, XT_DOXLITERAL, XT_FSDOTRECOVER, XT_DEFER_STORE, XT_EXIT
END FSDOTUSEMINUSTARPLUSFAT

# --- the FAT alone under the fs hooks ---

# ================================================================================
# : fat.add ( addr len c-addr u -- ) \ to the FAT; a whiteout deletes the file
# ================================================================================
COLON "fat.add", FATDOTADD /* ( addr len c-addr u -- ) to the FAT; a whiteout deletes the file */
    # dup 4 > if over 4 fs.wh compare 0= if
    .word XT_DUP, XT_FOUR, XT_GREATER, XT_DOCONDBRANCH, 1f, XT_OVER, XT_FOUR, XT_FSDOTWH, XT_COMPARE, XT_ZEROEQUAL, XT_DOCONDBRANCH, 1f
    # 4 /string 2dup fat.find if fat.delete else 2drop then 2drop exit
    .word XT_FOUR, XT_SLASHSTRING, XT_2DUP, XT_FATDOTFIND, XT_DOCONDBRANCH, 2f, XT_FATDOTDELETE, XT_DOBRANCH, 3f
2:  .word XT_2DROP
3:  .word XT_2DROP, XT_FINISH
    # then then fat.save ;
1:  .word XT_FATDOTSAVE, XT_EXIT
END FATDOTADD
# =================================================================================
# : fat.bad? ( -- 0 ) 0 ;            \ fs.bad: a FAT walk stops at no damaged block
# =================================================================================
COLON "fat.bad?", FATDOTBADQ
.word XT_ZERO, XT_EXIT
END FATDOTBADQ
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
# ====================================================================================
# : tar.dir ( -- )                  \ the tar files alone, then the hooks as they were
# ====================================================================================
COLON "tar.dir", TARDOTDIR /* ( -- ) the tar files alone, then the hooks as they were */
    # ['] fs.first defer@ fs.use-tar fs.dir
    .word XT_DOXLITERAL, XT_FSDOTFIRST, XT_DEFER_FETCH, XT_FSDOTUSEMINUSTAR, XT_FSDOTDIR
    # dup ['] fat+first = if fs.use-tar+fat then
    .word XT_DUP, XT_DOXLITERAL, XT_FATPLUSFIRST, XT_EQUAL, XT_DOCONDBRANCH, 1f, XT_FSDOTUSEMINUSTARPLUSFAT
1: 
    # ['] fat.first = if fs.use-fat then ;
    .word XT_DOXLITERAL, XT_FATDOTFIRST, XT_EQUAL, XT_DOCONDBRANCH, 2f, XT_FSDOTUSEMINUSFAT
2:  .word XT_EXIT
END TARDOTDIR

# --- the boot ---

# ================================================================================
# : fs.use-boot ( -- )
# ================================================================================
COLON "fs.use-boot", FSDOTUSEMINUSBOOT
/*
   fs.use-boot, in the pico2 turnkey before fs.boot: finish or drop a cut
   write, then the FAT alone. No boot.frt (or no valid FAT): fs.boot does
   nothing, the prompt at once; refill with lib/pico2/pico2w-fs.frt or make uf2.
*/
    # fat.mend fs.use-fat ;
    .word XT_FATDOTMEND, XT_FSDOTUSEMINUSFAT, XT_EXIT
END FSDOTUSEMINUSBOOT

# ================================================================================
# 0 value fat.booting                \ fs.fat-boot runs once at a time
# ================================================================================
VALUE "fat.booting", FATDOTBOOTING, 0x0
/*
   The tar boot.frt ends with fs.fat-boot: the FAT files join the fs words
   and the FAT boot.frt, if there is one, runs (caught). fs.included finds
   the FAT copy (the last match), so the tar boot.frt is not run again.
   Booted from the FAT alone (fs.use-boot), fs.fat-boot does nothing: one
   boot.frt serves both.
*/
END FATDOTBOOTING
# ================================================================================
# : fs.fat-boot ( -- )              \ fs.use-tar+fat, then boot.frt from the FAT
# ================================================================================
COLON "fs.fat-boot", FSDOTFATMINUSBOOT /* ( -- ) fs.use-tar+fat, then boot.frt from the FAT */
    # ['] fs.first defer@ ['] fat.first = if exit then
    .word XT_DOXLITERAL, XT_FSDOTFIRST, XT_DEFER_FETCH, XT_DOXLITERAL, XT_FATDOTFIRST, XT_EQUAL, XT_DOCONDBRANCH, 1f, XT_FINISH
1: 
    # fs.use-tar+fat fat.booting if exit then
    .word XT_FSDOTUSEMINUSTARPLUSFAT, XT_FATDOTBOOTING, XT_DOCONDBRANCH, 2f, XT_FINISH
2: 
    # s" boot.frt" fat.find 0= if exit then
    STRING "boot.frt"
    .word XT_FATDOTFIND, XT_ZEROEQUAL, XT_DOCONDBRANCH, 3f, XT_FINISH
3: 
    # true to fat.booting
    .word XT_TRUE, XT_DOTO, XT_FATDOTBOOTING
    # s" boot.frt" ['] fs.included catch
    STRING "boot.frt"
    .word XT_DOXLITERAL, XT_FSDOTINCLUDED, XT_CATCH
    # false to fat.booting
    .word XT_FALSE, XT_DOTO, XT_FATDOTBOOTING
    # ?dup if ." FAT boot.frt failed: " . cr 2drop then ;
    .word XT_QDUP, XT_DOCONDBRANCH, 4f
    STRING "FAT boot.frt failed: "
    .word XT_TYPE, XT_DOT, XT_CR, XT_2DROP
4:  .word XT_EXIT
END FSDOTFATMINUSBOOT
