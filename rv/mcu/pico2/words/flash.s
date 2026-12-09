/* SPDX-License-Identifier: GPL-3.0-only */
/*
   Pico 2 (RP2350), stage X: core in QSPI flash (XIP), RAM dictionary only
   (newpico2.md). Replaces core/words/flash.s, found first through the
   include search order (as on the CH32V307 and RA4M1).

   The flash dictionary is read-only: nothing is ever stored into the XIP
   window. Writing it (>flash, compiling into flash) throws EUNSUP.
   PVFLASH is SRAM here: its primitives are the core RAM versions.

   Same file in rv/mcu/pico2/words and arm/mcu/pico2/words: change both.
*/

COLON "~!i", TILDESTORE_I /* ( x addr -- ) flash dictionary is read-only: throws */
	.word XT_DOLITERAL, EUNSUP, XT_THROW
END TILDESTORE_I

COLON "~c!i", TILDECSTORE_I /* ( c addr -- ) flash dictionary is read-only: throws */
	.word XT_DOLITERAL, EUNSUP, XT_THROW
END TILDECSTORE_I

/* warm erases the first-boot page on every boot (the marker the linker
   puts there is never erased in read-only flash), so that page is a
   silent no-op; any other page throws. */
COLON "~flash.erase", TILDEFLASH_ERASE /* ( addr -- ) no-op for the first-boot page, else throws */
	.word XT_FIRST_BOOT_START, XT_EQUAL, XT_DOCONDBRANCH, 1f
	.word XT_EXIT
1:	.word XT_DOLITERAL, EUNSUP, XT_THROW
END TILDEFLASH_ERASE

/* PVFLASH primitives: SRAM, as core/words/flash.s */

NOCOLON "~2!pvf", TILDE2STORE_PVF /* ( x1 x2 addr -- ) [addr] = x2, [addr+cellsize] = x1 (in the PV flash) */
	/* don't allow writing below pvflash.start */
	.word XT_DUP, XT_PVFLASH_START, XT_LESS, XT_DOCONDBRANCH, 1f
		.word XT_DOLITERAL, EFWADDR, XT_THROW
1:	/* then */
	.word XT_2STORE, XT_EXIT
END TILDE2STORE_PVF

COLON "~pvflash.erase", TILDEPVFLASH_ERASE /* ( addr -- ) erase PV flash page at addr */
    .word XT_DUP, XT_PVFLASH_PAGE, XT_PLUS, XT_SWAP, XT_DODO
1:
		.word XT_PVFLASH_ERASED, XT_I, XT_STORE
	.word XT_DOLITERAL, 4, XT_DOPLUSLOOP, 1b
	.word XT_EXIT
END TILDEPVFLASH_ERASE

/* compiling into flash (memmode true, ram>flash): read-only, throws */

COLON "~c,", TILDECCOMMA /* ( c -- ) flash dictionary is read-only: throws */
	.word XT_DOLITERAL, EUNSUP, XT_THROW
END TILDECCOMMA

COLON "~dallot", TILDEDALLOT /* ( u -- ) flash dictionary is read-only: throws */
	.word XT_DOLITERAL, EUNSUP, XT_THROW
END TILDEDALLOT

COLON "~,", TILDECOMMA /* ( x -- ) flash dictionary is read-only: throws */
	.word XT_DOLITERAL, EUNSUP, XT_THROW
END TILDECOMMA
