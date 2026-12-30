\ # SPDX-License-Identifier: GPL-3.0-only

:~ value.compile ( x "name" -- ) \ compile value body shared by value and value~
    (create) reveal
    ['] (value) @ compile,
{{ .if WANT_TRANSPILER == YES }}
    tpile.lit
{{ .endif }}
    memmode if
        dup ram,            \ flash mode : ram pool a and [a]=x
    else
        dp 4 cells + ,      \ ram mode   : ram dictionary a
    then
    dup ,                   \  +4 default
    ['] @ ,                 \  +8 getter
    ['] ! ,                 \ +12 setter
    memmode if
        drop
    else
        ,
    then                    \ ram mode : [a]=x
    symbol XT_LBRACKET execute flash.flush
{{ .if WANT_TRANSPILER == YES }}
    tpile.end
{{ .endif }}
;

: value ( x "name" -- ) \ create value "name" with initial of x
    flag.value flag.init or to flag.header
{{ .if WANT_TRANSPILER == YES }}
    tpile.word
{{ .endif }}
    value.compile ;

\ Equivalent to value; the only difference is that it will transpile as NOVAL.
: value~ ( x "name" -- ) \ create a value that will transpile as NOVAL
    flag.value flag.init or to flag.header
{{ .if WANT_TRANSPILER == YES }}
    tpile.noword
{{ .endif }}
    value.compile ;
