# SPDX-License-Identifier: GPL-3.0-only
/*
   dreserve: reserve dictionary space without writing it, for a cell that
   is written later (>mark: the branch target, filled by >resolve with !i;
   <builds: the does> slot). Part of the flash framework, in every build:
   ram>flash and flash>ram (flash-common.s) switch it as they switch
   c, , and dallot.

   In flash, a page is erased when dp enters it (~dallot); moving dp past
   a page start without that leaves the page holding whatever an earlier
   compile left there, and the next write fails its read back (snag 86).
   ~dreserve checks every cell it steps over, as u can be more than one
   (<builds under RA_FLASH, flash.cell 8). Generic in flash.page and
   flash.erase, so no target overrides it: this file is not replaced by
   a target's words/flash.s.
*/

DEFER "dreserve", DRESERVE, XT_CARETDRESERVE /* ( u -- ) reserve u bytes in the dictionary, not written */
END DRESERVE

COLON "^dreserve", CARETDRESERVE /* ( u -- ) RAM: reserve u bytes in the dictionary */
	.word XT_DP, XT_PLUS, XT_DOTO, XT_DP
	.word XT_EXIT
END CARETDRESERVE

COLON "~dreserve", TILDEDRESERVE /* ( u -- ) FLASH: reserve u bytes (whole cells), erasing each page dp enters */
	# 0 ?do
	.word XT_ZERO, XT_QDOCHECK, XT_DOCONDBRANCH, 3f, XT_DODO
	#   dp flash.page mod 0= if dp flash.erase then
1:	.word XT_DP, XT_FLASH_PAGE, XT_MOD, XT_ZEROEQUAL, XT_DOCONDBRANCH, 2f
	.word XT_DP, XT_FLASH_ERASE
	#   dp cell+ to dp
2:	.word XT_DP, XT_CELLPLUS, XT_DOTO, XT_DP
	# cell +loop ;
	.word XT_CELL, XT_DOPLUSLOOP, 1b
3:	.word XT_EXIT
END TILDEDRESERVE
