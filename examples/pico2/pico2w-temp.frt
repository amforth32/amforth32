\ pico2w-temp.frt: broadcast the chip temperature in the Bluetooth advert
\ (Pico 2 W). Any BLE scanner (LightBlue, nRF Connect) shows the name
\ "AmForth 26.7C" and the manufacturer data FFFF ss tt tt: company id
\ $FFFF (reserved for tests), a sequence byte, the temperature in tenths of
\ a degree C (signed 16-bit, little-endian; 0B01 = $010B = 26.7 C).
\
\ Needs cyw.frt with BT advertising on (demo, lib/pico2/pico2w-demo-full.frt) and
\ adc.frt. The power-up demo runs it: stored as temp.frt in the archive.
\
\   temp.on      task 4 reads and updates every 2 s
\   temp.off     stop; the advert is "AmForth" again
\   temp.once    one update now, printed

[undefined] adc.temp@ [if] fs.include adc.frt [then]

4 constant temp.task#
#2000 constant temp.period              \ ms between updates
variable temp.seq
variable temp.data                      \ sequence, temperature lo, hi

\ Pictured output is safe in a task: each task has its own hold buffer.
: temp.name ( t10 -- c-addr u )  \ "AmForth 26.7C" in this task's hold buffer
  dup abs 0 <#  [char] C hold  #  [char] . hold  #s  rot sign
  s" AmForth " holds  #> ;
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
