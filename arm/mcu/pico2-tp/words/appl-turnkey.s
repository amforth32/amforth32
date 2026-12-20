/* SPDX-License-Identifier: GPL-3.0-only */

COLON "appl-turnkey", APPLTURNKEY /* ( -- ) minimal turnkey: UART console and banner; no USB, no boot.frt */
  .word XT_DOLITERAL, UART0_BASE, XT_UART_INIT

  .word XT_DECIMAL
  .word XT_DOT_VER
  .word XT_SPACE, XT_ENV_BOARD, XT_TYPE, XT_CR
  .word XT_ENV_DOT_BUILD
  .word XT_EXIT
END APPLTURNKEY
