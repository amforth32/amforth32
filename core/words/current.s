# SPDX-License-Identifier: GPL-3.0-only

VALUE "current", CURRENT, XT_RAM_WORDLIST /* current compilation wordlist */
END CURRENT

COLON "get-current", GET_CURRENT /* ( -- wid ) get current compilation word list */
    .word XT_CURRENT,XT_EXIT
END GET_CURRENT

COLON "set-current", SETMINUSCURRENT /* ( wid -- ) set current compilation word list to wid */
	.word XT_DOXLITERAL
	.word XT_CURRENT
	.word XT_DEFER_STORE
	.word XT_EXIT
END SETMINUSCURRENT

VALUE "top" , TOP , 0
END TOP

COLON ">top" , TO_TOP
  .word XT_DOLITERAL, XT_TOP , XT_DOTO , XT_CURRENT
  .word XT_EXIT
END TO_TOP

COLON "top>" , FROM_TOP
  .word XT_DOLITERAL, XT_RAM_WORDLIST , XT_DOTO , XT_CURRENT
  .word XT_EXIT
END FROM_TOP
