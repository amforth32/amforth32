/* SPDX-License-Identifier: GPL-3.0-only */
/*
   Pico 2 (RP2350): flash framework words (newpico2.md stage W,
   decisions 72-74). Replaces core/words/flash.s, found first through the
   include search order (as on the CH32V307 and RA4M1).

   The QSPI NOR flash is written by the RAM routine pico_flash_op
   (words/flash.k) through the code words (n!i) and (flash.erase)
   (words/flash-prims.s); flash.program writes a RAM buffer in one call
   of the routine ((flash.program), op 3), for whole pages (fs-fat.frt). A byte can be programmed once after an erase
   (bits only go 1 -> 0), so as on the CH32V307 only erased cells are
   written; every write is read back and throws EROWRT on a mismatch.

   Compiling goes through the cache, as on the CH32V307: dp.cache,
   flash.cache (one cell), callot; ~dallot writes flash.cache with
   flash.write when dp.cache reaches flash.cell and erases each 4K page
   when dp enters it. One primitive (n!i) writes flash.cell bytes, fed
   from the cache (flash.write) or the stack (~!i). Written generic in
   flash.cell (1, 2 or 4; config.inc), so only config.inc changes to try
   another; ~c!i only works with flash.cell 1, else EUNSUP.

   Erase and write only in [dp0.flash, fat.end): user dictionary, pvalue
   arenas and the FAT, never the core image (EFWADDR). The RAM routine refuses
   outside [first_boot, fat.end) as well.

   PVFLASH (pvalue arenas) is flash too, written the same way (stage W3).

   Same file in rv/mcu/pico2/words and arm/mcu/pico2/words: change both.
*/

.if flash_cell >= cellsize
.equ FL_CELL_MASK, -1
.else
.equ FL_CELL_MASK, (1 << (8 * flash_cell)) - 1
.endif

VALUE "dp.cache" , DP_CACHE , 0
END DP_CACHE
VARIABLE "flash.cache" , FLASH_CACHE
END FLASH_CACHE

COLON "callot" , CALLOT /* ( u -- ) FLASH: allot u bytes in flash.cache */
	.word XT_DP_CACHE, XT_PLUS, XT_DOTO, XT_DP_CACHE
	.word XT_EXIT
END CALLOT

NOCOLON "(flash.range)", FLASH_RANGE /* ( addr -- addr ) throw EFWADDR unless dp0.flash <= addr < fat.end */
	.word XT_DUP, XT_DP0_FLASH, XT_FAT_END, XT_WITHIN
	.word XT_DOCONDBRANCH, 1f
	.word XT_EXIT
1:	.word XT_DOLITERAL, EFWADDR, XT_THROW
END FLASH_RANGE

NOCOLON "(!iv)", STORE_IV /* ( x addr -- ) write flash.cell bytes of x at addr, read back, EROWRT on mismatch */
	.word XT_2DUP, XT_N_STORE_I
	.word XT_FETCH, XT_DOLITERAL, FL_CELL_MASK, XT_AND
	.word XT_SWAP, XT_DOLITERAL, FL_CELL_MASK, XT_AND
	.word XT_NOTEQUAL, XT_DOCONDBRANCH, 1f
	.word XT_DOLITERAL, EROWRT, XT_THROW
1:	.word XT_EXIT
END STORE_IV

COLON "flash.write", FLASHDOTWRITE /* ( dp -- ) FLASH: write flash.cache to the flash.cell BEFORE dp */
	.word XT_FLASH_CACHE, XT_FETCH
	.word XT_SWAP, XT_FLASH_CELL, XT_MINUS
	.word XT_STORE_IV
	.word XT_EXIT
END FLASHDOTWRITE

/* ---------------------------------------------------------------------- */
/* framework primitives (defer targets of !i c!i flash.erase) */

COLON "~!i", TILDESTORE_I /* ( x addr -- ) write x at addr in flash (cell aligned, erased) */
	.word XT_FLASH_RANGE
	.word XT_DUP, XT_DOLITERAL, cellsize - 1, XT_AND
	.word XT_DOCONDBRANCH, 1f
	.word XT_DOLITERAL, EALIGN, XT_THROW
1:	/* cellsize / flash.cell pieces, low first */
	.word XT_DOLITERAL, cellsize / flash_cell, XT_ZERO, XT_DODO
2:	.word XT_2DUP, XT_SWAP, XT_DOLITERAL, FL_CELL_MASK, XT_AND
	.word XT_SWAP, XT_STORE_IV
	.word XT_SWAP, XT_DOLITERAL, 8 * flash_cell, XT_RSHIFT
	.word XT_SWAP, XT_FLASH_CELL, XT_PLUS
	.word XT_DOLOOP, 2b
	.word XT_2DROP
	.word XT_EXIT
END TILDESTORE_I

COLON "~c!i", TILDECSTORE_I /* ( c addr -- ) write c at addr in flash (only with flash.cell 1, else EUNSUP) */
.if flash_cell == 1
	.word XT_FLASH_RANGE, XT_STORE_IV
	.word XT_EXIT
.else
	.word XT_DOLITERAL, EUNSUP, XT_THROW
.endif
END TILDECSTORE_I

COLON "flash.program", FLASHDOTPROGRAM /* ( src dst len -- ) FLASH: program len bytes from RAM src at dst (erased), read back, EROWRT on mismatch */
	.word XT_DUP, XT_ZEROEQUAL, XT_DOCONDBRANCH, 1f
	.word XT_DROP, XT_2DROP, XT_EXIT
1:	.word XT_OVER, XT_FLASH_RANGE, XT_DROP
	.word XT_2DUP, XT_PLUS, XT_1MINUS, XT_FLASH_RANGE, XT_DROP
	.word XT_TO_R, XT_2DUP, XT_R_FETCH, XT_PDOFLASH_PROGRAM
	.word XT_R_FROM, XT_ZERO, XT_DODO
2:	.word XT_OVER, XT_I, XT_PLUS, XT_CFETCH
	.word XT_OVER, XT_I, XT_PLUS, XT_CFETCH
	.word XT_NOTEQUAL, XT_DOCONDBRANCH, 3f
	.word XT_DOLITERAL, EROWRT, XT_THROW
3:	.word XT_DOLOOP, 2b
	.word XT_2DROP
	.word XT_EXIT
END FLASHDOTPROGRAM

COLON "~flash.erase", TILDEFLASH_ERASE /* ( addr -- ) erase the 4K flash page at addr, EROWRT if not erased */
	.word XT_FLASH_RANGE
	.word XT_DOLITERAL, -flash_page, XT_AND
	.word XT_DUP, XT_PDOFLASH_ERASE
	.word XT_FETCH, XT_FLASH_ERASED, XT_NOTEQUAL
	.word XT_DOCONDBRANCH, 1f
	.word XT_DOLITERAL, EROWRT, XT_THROW
1:	.word XT_EXIT
END TILDEFLASH_ERASE

/* ---------------------------------------------------------------------- */
/* PVFLASH primitives: PVFLASH is two 4K sectors of the QSPI flash just
   below the file system (pico2.ld, decision 75), written like the flash
   dictionary (as on the CH32V307) */

NOCOLON "~2!pvf", TILDE2STORE_PVF /* ( x1 x2 addr -- ) [addr] = x2, [addr+cellsize] = x1 (in the PV flash) */
	/* don't allow writing below pvflash.start */
	.word XT_DUP, XT_PVFLASH_START, XT_LESS, XT_DOCONDBRANCH, 1f
		.word XT_DOLITERAL, EFWADDR, XT_THROW
1:	/* then */
	.word XT_TUCK, XT_STORE_I
	.word XT_CELLPLUS, XT_STORE_I
	.word XT_EXIT
END TILDE2STORE_PVF

COLON "~pvflash.erase", TILDEPVFLASH_ERASE /* ( addr -- ) erase PV flash page at addr */
	.word XT_TILDEFLASH_ERASE
	.word XT_EXIT
END TILDEPVFLASH_ERASE

/* ---------------------------------------------------------------------- */
/* compiling into flash (memmode true, ram>flash): through flash.cache */

COLON "~c,", TILDECCOMMA /* ( c -- ) compile c into the flash dictionary */
	.word XT_FLASH_CACHE, XT_DP_CACHE, XT_PLUS, XT_CSTORE
	.word XT_ONE, XT_DALLOT
	.word XT_EXIT
END TILDECCOMMA

COLON "~,", TILDECOMMA /* ( x -- ) compile x into the flash dictionary (cell aligned) */
	.word XT_DALIGN
	/* cellsize / flash.cell pieces, low first; dp.cache is 0 here */
	.word XT_DOLITERAL, cellsize / flash_cell, XT_ZERO, XT_DODO
1:	.word XT_DUP, XT_FLASH_CACHE, XT_DP_CACHE, XT_PLUS, XT_STORE
	.word XT_FLASH_CELL, XT_DALLOT
	.word XT_DOLITERAL, 8 * flash_cell, XT_RSHIFT
	.word XT_DOLOOP, 1b
	.word XT_DROP
	.word XT_EXIT
END TILDECOMMA

COLON "~dallot", TILDEDALLOT /* ( u -- ) allot u bytes in the flash dictionary */
	/* dp at the start of a flash page? erase it (cache must be empty) */
	.word XT_DP, XT_FLASH_PAGE, XT_MOD, XT_ZEROEQUAL
	.word XT_DOCONDBRANCH, 1f
	.word XT_DP_CACHE, XT_ZEROEQUAL
	.word XT_DOCONDBRANCH, 2f
	.word XT_DP, XT_TILDEFLASH_ERASE
	.word XT_DOBRANCH, 1f
2:	.word XT_DROP
	.word XT_DOLITERAL, EFCACHE, XT_THROW
1:	.word XT_TO_R
	/* u + dp.cache < flash.cell: only allot in the cache */
	.word XT_R_FETCH, XT_DP_CACHE, XT_PLUS, XT_FLASH_CELL, XT_LESS
	.word XT_DOCONDBRANCH, 3f
	.word XT_R_FETCH, XT_CALLOT
	.word XT_R_FROM, XT_DP, XT_PLUS, XT_DOTO, XT_DP
	.word XT_EXIT
3:	/* u + dp.cache = flash.cell: advance dp and write the cache */
	.word XT_R_FETCH, XT_DP_CACHE, XT_PLUS, XT_FLASH_CELL, XT_EQUAL
	.word XT_DOCONDBRANCH, 4f
	.word XT_ZERO, XT_DOTO, XT_DP_CACHE
	.word XT_R_FROM, XT_DP, XT_PLUS, XT_DUP, XT_DOTO, XT_DP
	.word XT_FLASHDOTWRITE
	.word XT_EXIT
4:	/* more than the cache holds */
	.word XT_R_FROM, XT_DROP
	.word XT_DOLITERAL, EFCELLA, XT_THROW
END TILDEDALLOT
