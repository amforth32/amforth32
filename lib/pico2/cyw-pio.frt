\ cyw-pio.frt: the CYW43439 gSPI bit layer on PIO (lib/pico2/pio.frt) in place of
\ the bit-banged one (words/cyw-spi.s): cyw.wl.pins cyw.spi.tx cyw.spi.rx
\ with the same names and stack effects, so cyw.frt loaded after this file
\ talks to the chip through PIO, the data words by DMA. Needs gpio.frt,
\ pio.frt and pico2-dma.frt.
\ Pins: WL_D GP24 (out, set and in pin), WL_CLK GP29 (side-set) on the
\ PIO; WL_CS GP25 and WL_ON GP23 stay on SIO.
\ gSPI: half duplex on WL_D, MSB first; the chip samples on the rising
\ edge, the host samples on its rising edge (as embassy-rs cyw43-pio).

\ one transaction: TX FIFO gets bits to write - 1, bits to read - 1, then
\ the words to write; the RX FIFO gives the words read (data, status)
<pio
1 sideset
<wrap
  #32 x out, 0 side,              \ bits to write - 1
  #32 y out, 0 side,              \ bits to read - 1
  1 pindirs set, 0 side,
  begin,
    1 pins out, 0 side,
  ~x until, 1 side,               \ jmp x--: the chip samples
  0 pindirs set, 0 side,          \ turnaround
  nop, 0 side,
  begin,
    1 pins in, 1 side,
  ~y until, 0 side,               \ jmp y--: the chip moves on
wrap>
pio> cyw.pio

8 constant cyw.sm                 \ PIO2 SM0
\ the WL pins are system pins: gpio.frt's words refuse them (-266), so the
\ driver writes the registers itself, as the core's cyw.wl.pins does
: cyw.>pio ( pin -- ) 8 swap 8 * pin.io + 4 + ! ;   \ GPIOn_CTRL: function PIO2
: cyw.cs ( f -- )                 \ WL_CS (GP25, SIO): true = low, selected
  1 #25 lshift pin.sio rot if $20 else $18 then + ! ;
#40 value cyw.mhz                 \ SM clock; 2 cycles a bit: 20 MHz gSPI
#11 constant cyw.dma              \ DMA channel for the data words

: cyw.pio.start ( -- )            \ the program on cyw.sm, WL_D and WL_CLK to it
  dma.on cyw.pio cyw.sm sm.load
  cyw.mhz cyw.sm sm.mhz!
  #24 1 cyw.sm sm.setpins!
  #24 1 cyw.sm sm.outpins!
  #24 cyw.sm sm.inbase!
  #29 cyw.sm sm.sidepins!
  #29 1 false cyw.sm sm.levels!   \ WL_CLK low, an output
  #29 1 true cyw.sm sm.dirs!
  #24 1 false cyw.sm sm.levels!   \ WL_D low, an output, until the first
  #24 1 true cyw.sm sm.dirs!      \ transaction: the chip powers up in gSPI
  #24 cyw.>pio #29 cyw.>pio       \ then the pins to the PIO
  #32 cyw.sm sm.autopull<
  #32 cyw.sm sm.autopush<
  cyw.sm sm.go ;

\ the core word puts all four pins on SIO (chip off, CS high); then
\ WL_D and WL_CLK go to the PIO
: cyw.wl.pins ( -- ) cyw.wl.pins cyw.pio.start ;

: cyw.spi.tx ( addr n -- status ) \ send n words from addr (command word first)
  true cyw.cs
  dup #32 * 1- cyw.sm >sm #31 cyw.sm >sm
  cyw.dma cyw.sm dma>sm
  cyw.sm sm> false cyw.cs ;      \ the status comes after the last word sent
: cyw.spi.rx ( cmd addr n -- status ) \ send cmd, read n words to addr
  true cyw.cs
  #31 cyw.sm >sm dup 1+ #32 * 1- cyw.sm >sm rot cyw.sm >sm
  ?dup if cyw.dma cyw.sm sm>dma cyw.dma cyw.sm dma.wait else drop then
  cyw.sm sm> false cyw.cs ;
