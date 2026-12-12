# SPDX-License-Identifier: GPL-3.0-only

ENVIRONMENT "/hold", SLASH_HOLD /* ( -- u ) size of the pictured numeric output buffer (per task) */
    .word XT_DOLITERAL, hold_size
    .word XT_EXIT
END SLASH_HOLD
