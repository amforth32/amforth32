# SPDX-License-Identifier: GPL-3.0-only

NOCOLON "variable.compile", VARIABLEDOTCOMPILE /* ( "<spaces>name" -- ) compile variable body shared by variable and variable~ */
      .word XT_DOCREATE
      .word XT_REVEAL
      .word XT_COMPILE
      .word PFA_DOVARIABLE
      .word XT_ZERO
      .word XT_RAMCOMMA
      .word XT_LBRACKET
      .word XT_FLASHDOTFLUSH
.if WANT_TRANSPILER == YES
      .word XT_TPILEDOTEND
.endif
      .word XT_EXIT
END VARIABLEDOTCOMPILE

COLON "variable", VARIABLE /* ( "<spaces>name" -- ) create variable definition for name */
      .word XT_FLAGDOTVAR
      .word XT_DOTO
      .word XT_FLAGDOTHEADER
.if WANT_TRANSPILER == YES
      .word XT_TPILEDOTWORD
.endif
      .word XT_VARIABLEDOTCOMPILE
      .word XT_EXIT
END VARIABLE

COLON "variable~", VARIABLETILDE /* ( "<spaces>name" -- ) create a variable that will transpile as NOVAR */
/* Equivalent to variable; the only difference is that it will transpile as NOVAR. */
      .word XT_FLAGDOTVAR
      .word XT_DOTO
      .word XT_FLAGDOTHEADER
.if WANT_TRANSPILER == YES
      .word XT_TPILEDOTNOWORD
.endif
      .word XT_VARIABLEDOTCOMPILE
      .word XT_EXIT
END VARIABLETILDE


NOCOLON "nvariable.compile", NVARIABLEDOTCOMPILE /* ( n "<spaces>name" -- ) compile nvariable body shared by nvariable and nvariable~ */
      .word XT_DOCREATE
      .word XT_REVEAL
      .word XT_COMPILE
      .word PFA_DOVARIABLE
.if WANT_TRANSPILER == YES
      .word XT_TPILEDOTLIT
.endif
      .word XT_ZERO
      .word XT_SWAP
      .word XT_NRAMCOMMA
      .word XT_LBRACKET
      .word XT_FLASHDOTFLUSH
.if WANT_TRANSPILER == YES
      .word XT_TPILEDOTEND
.endif
      .word XT_EXIT
END NVARIABLEDOTCOMPILE

COLON "nvariable", NVARIABLE /* ( n "<spaces>name" -- ) create variable definition for name */
      .word XT_FLAGDOTVAR
      .word XT_DOTO
      .word XT_FLAGDOTHEADER
.if WANT_TRANSPILER == YES
      .word XT_TPILEDOTWORD
.endif
      .word XT_NVARIABLEDOTCOMPILE
      .word XT_EXIT
END NVARIABLE

COLON "nvariable~", NVARIABLETILDE /* ( n "<spaces>name" -- ) create an nvariable that will transpile as NONVAR */
/* Equivalent to nvariable; the only difference is that it will transpile as NONVAR. */
      .word XT_FLAGDOTVAR
      .word XT_DOTO
      .word XT_FLAGDOTHEADER
.if WANT_TRANSPILER == YES
      .word XT_TPILEDOTNOWORD
.endif
      .word XT_NVARIABLEDOTCOMPILE
      .word XT_EXIT
END NVARIABLETILDE
