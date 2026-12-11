\ pico2w-temp.frt: broadcast the chip temperature in the Bluetooth advert
\ (Pico 2 W). Any BLE scanner (LightBlue, nRF Connect) shows the name
\ "AmForth 26.7C" and the manufacturer data FFFF ss tt tt: company id
\ $FFFF (reserved for tests), a sequence byte, the temperature in tenths of
\ a degree C (signed 16-bit, little-endian; 0B01 = $010B = 26.7 C).
\
\ Needs cyw.frt with BT advertising on (boot.frt's demo) and adc.frt.
\
\   temp.on      task 4 reads and updates every 2 s
\   temp.off     stop; the advert is "AmForth" again
\   temp.once    one update now, printed

[undefined] adc.temp@ [if] fs.include adc.frt [then]

4 constant temp.task#
#2000 constant temp.period              \ ms between updates
variable temp.seq
variable temp.buf  3 cells allot        \ the name, 16 bytes
variable temp.data                      \ sequence, temperature lo, hi

\ No <# #> here: the hold buffer (HLD) is shared by all tasks, and the
\ operator's . or type pauses in emit half way through using it.
variable temp.n
: temp.c, ( c -- )  temp.buf temp.n @ + c!  1 temp.n +! ;
: temp.d, ( n -- )  [char] 0 + temp.c, ;   \ one digit
: temp.name ( t10 -- c-addr u )  \ "AmForth 26.7C" in temp.buf
  s" AmForth " temp.buf swap move  8 temp.n !
  dup 0< if [char] - temp.c, negate then
  #10 /mod                                  ( tenths whole )
  dup #100 / ?dup if temp.d, then
  dup 9 > if dup #10 / #10 mod temp.d, then
  #10 mod temp.d,  [char] . temp.c,  temp.d,  [char] C temp.c,
  temp.buf temp.n @ ;
: temp.data! ( t10 -- )  \ next sequence number, the temperature
  temp.seq @ 1+ $ff and dup temp.seq !  temp.data c!
  dup temp.data 1+ c!  8 rshift temp.data 2 + c! ;
: temp.advert ( t10 -- f )  \ name and data into the advert; true when accepted
  dup temp.data!  temp.name cyw.le.name!  temp.data 3 $FFFF cyw.le.mfr!  cyw.le.update ;

: temp-task ( -- )  \ task: read, advertise, wait; silent
  begin  adc.temp@ ['] temp.advert catch 2drop  temp.period ms  again ;
: temp.on ( -- )
  temp.task# task.active? if exit then
  ['] temp-task temp.task# task!  temp.task# +task  multi ;
: temp.off ( -- )
  temp.task# task.active? if temp.task# cyw.-task then
  0 cyw.le.mfr c!  s" AmForth" cyw.le.name!  cyw.le.update drop ;
: temp.once ( -- )  adc.temp@ dup adc.t.  temp.advert . ;
