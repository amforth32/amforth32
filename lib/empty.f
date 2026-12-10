: empty.ram \# ( -- ) empty the RAM dictionary
    0 is ram-wordlist
    memmode if
        dp0.ram is dp.ram
    else
        dp0.ram is dp 
    then
;

: empty.flash \# ( -- ) empty the flash dictionary
    core-wordlist to forth-wordlist   \ pvalues: to logs the new value
    vp0 to vp                         \ in PVFLASH, is would not
    dp0.flash flash.erase
    memmode if
        dp0.flash is dp
    else
        dp0.flash is dp.flash
    then
;

    

    
