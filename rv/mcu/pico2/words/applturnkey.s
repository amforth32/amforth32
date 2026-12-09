# SPDX-License-Identifier: GPL-3.0-only

COLON "applturnkey", APPLTURNKEY /* ( -- ) default turnkey: console init and banner */
  .word XT_DECIMAL
  .word XT_USART1_INIT

  .word XT_DOT_VER, XT_SPACE
  .word XT_ENV_BOARD, XT_TYPE
  .word XT_SPACE, XT_ENV_BUILD_TYPE, XT_TYPE, XT_CR
  .word XT_ENV_DOT_BUILD

  /* as on RV QEMU: clear newest, so :noname works as the first command */
  .word XT_ZERO, XT_NEWEST, XT_STORE
  .word XT_ZERO, XT_NEWEST, XT_CELLPLUS, XT_STORE

  /* boot.frt from the file system, unless a key within 2 s (words/fs-boot.s) */
  .word XT_FSDOTBOOT

  .word XT_EXIT
END APPLTURNKEY
