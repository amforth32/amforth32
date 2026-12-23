# SPDX-License-Identifier: GPL-3.0-only

CODEWORD "hart.block", HARTDOTBLOCK /* ( -- a ) this hart's block (core/amforth32.s, HARTS) */
     savetos
     HART_BLOCK s3
     NEXT
END HARTDOTBLOCK
