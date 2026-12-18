\ pico2-adc.frt: ADC words for the Raspberry Pi Pico 2 W (RP2350A)
\ Arm and RISC-V cores alike, RAM or flash (>flash fs.include adc.frt >ram).
\ Stored in the file system as adc.frt. No interrupts, no FIFO, no DMA.
\ Registers: pico-sdk src/rp2350/hardware_regs (adc.h, clocks.h, resets.h).
\
\ Inputs: 0-2 = GP26-28, 4 = the on-chip temperature sensor. Input 3 is
\ GP29, the CYW43439's SPI clock on the Pico 2 W: it throws -266 "pin in
\ system use", as the GPIO words do. 12 bits, 0 .. 3.3 V (ADC_AVDD).
\
\   adc.init             clock, reset, enable (adc@ does it when needed)
\   0 adc.pin            GP26 analogue (function null, no pulls, input off)
\   0 adc@ .             one conversion of input 0: 0-4095
\   0 adc@ adc.mv .      the same in millivolts
\   adc.temp.            chip temperature, e.g. 26.7 C
\
\ The temperature sensor is rough (a few degrees absolute) and reads the
\ die, warmer than the room: T = 27 - (V - 0.706) / 0.001721.

$400a0000 constant adc.base     \ CS +0, RESULT +4
$40010000 constant adc.clocks   \ CLK_ADC_CTRL +$6c, CLK_ADC_DIV +$70
$40020000 constant adc.resets   \ RESET +0, RESET_DONE +8 (ADC: bit 0)
$40058000 constant adc.pll-usb  \ PLL_USB CS: bit 31 LOCK
$40028000 constant adc.io       \ IO_BANK0: GPn CTRL at 8n+4
$40038000 constant adc.pads     \ PADS_BANK0: GPn at 4+4n
$2000 constant adc.set          \ atomic set alias
$3000 constant adc.clr          \ atomic clear alias
4 constant adc.ts               \ temperature sensor input
#-266 constant adc.esys          \ "pin in system use" (core EPINSYS)

\ --- clock, reset, enable ---------------------------------------------------

: adc.ready? ( -- f )  adc.base @ $100 and 0<> ;    \ CS.READY
: adc.up? ( -- f )  adc.resets 8 + @ 1 and 0<> ;    \ out of reset
: adc.on? ( -- f )  adc.up? if adc.base @ 1 and 0<> else false then ;  \ CS.EN
: adc.clock ( -- )  \ clk_adc 48 MHz from PLL_USB, divider 1 (as usb.clock)
  adc.clocks $6c + @ $800 and if exit then          \ already running
  adc.pll-usb @ 0< 0= abort" adc: PLL_USB not locked"
  0 adc.clocks $6c + !  1 #16 lshift adc.clocks $70 + !  $800 adc.clocks $6c + ! ;
: adc.init ( -- )  \ clock, ADC through reset, enabled with the sensor on
  adc.clock
  1 adc.resets adc.set + !  1 adc.resets adc.clr + !  begin adc.up? until
  3 adc.base !  begin adc.ready? until ;            \ CS: EN, TS_EN

\ --- inputs -----------------------------------------------------------------

: adc.ch ( ch -- ch )  \ throw unless ch is 0-2 or 4
  dup 3 = if adc.esys throw then  dup 0 5 within 0= if #-24 throw then ;
: adc.pin ( ch -- )  \ GP26+ch analogue: function null, no pulls, input off, ISO off
  adc.ch  dup adc.ts = if #-24 throw then  #26 +
  $1f over 8 * 4 + adc.io + !
  4 * 4 + adc.pads +  dup @ $14c invert and swap ! ;
: adc@ ( ch -- u )  \ one conversion of input ch: 0-4095
  adc.ch  adc.on? 0= if adc.init then
  #12 lshift 7 or adc.base !            \ AINSEL, START_ONCE, TS_EN, EN
  begin adc.ready? until  adc.base 4 + @ ;
: adc.avg ( ch n -- u )  \ mean of n conversions of input ch
  0 swap dup >r 0 ?do over adc@ + loop nip r> / ;
: adc.mv ( u -- mv )  #3300 #4096 */ ;    \ reading to millivolts (3.3 V reference)

\ --- temperature ------------------------------------------------------------

: adc.temp@ ( -- t10 )  \ chip temperature in tenths of a degree C (16 readings)
  adc.ts #16 adc.avg  #3300000 #4096 */    \ microvolts
  #706000 - #10 #1721 */  #270 swap - ;
: adc.t. ( t10 -- )  \ print tenths of a degree as 26.7 C
  dup abs 0 <# # [char] . hold #s rot sign #> type ."  C " ;
: adc.temp. ( -- )  adc.temp@ adc.t. ;  \ print the chip temperature
