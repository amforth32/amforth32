\ # SPDX-License-Identifier: GPL-3.0-only

: value \# ( x "name" -- ) create value "name" with initial of x 
    flag.value flag.init or to flag.header
{
    .if WANT_TRANSPILER == YES
    .word XT_TPILE_WORD
    .endif
}
    (create) reveal
    ['] (value) @ compile,
        
{
    .if WANT_TRANSPILER == YES
    .word XT_TPILE_LIT
    .endif
}        
    memmode if
        dup ram,            \# flash mode : ram pool a and [a]=x 
    else
        dp 4 cells + ,      \# ram mode   : ram dictionary a
    then                    
    dup ,                   \#  +4 default
    ['] @ ,                 \#  +8 getter
    ['] ! ,                 \# +12 setter  
    memmode if
        drop
    else
        ,
    then                    \# ram mode : [a]=x
    [ flash.flush
    {
    .if WANT_TRANSPILER == YES
    .word XT_TPILE_END
    .endif
    }
;
