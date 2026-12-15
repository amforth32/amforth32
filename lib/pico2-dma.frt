\ pico2-dma.frt: DMA on the RP2350 (Pico 2), the minimum to feed a PIO
\ state machine from memory and to read one into memory, paced by the
\ state machine's DREQ. Needs pio.frt (resets sm.txf sm.rxf sm.dreq).
\ Channel registers at $50000000 + $40 * ch: READ_ADDR +0, WRITE_ADDR +4,
\ TRANS_COUNT +8, CTRL_TRIG +$C (written last: it starts the transfer).

$50000000 constant dma.base
: dma.on ( -- )                   \ the DMA out of reset (RESETS bit 2)
  4 resets $3000 + ! begin resets 8 + @ 4 and until ;
: dma.ch ( ch -- addr ) $40 * dma.base + ;
: dma.busy? ( ch -- f ) dma.ch $C + @ 1 #26 lshift and 0<> ;

\ control: on, 32-bit words, IRQ_QUIET, no chaining (CHAIN_TO = itself),
\ TREQ_SEL dreq; or INCR_READ ($10) / INCR_WRITE ($40) to it
: dma.ctrl ( dreq ch -- x ) #13 lshift swap #17 lshift or $800009 or ;
0 value dma.c                     \ dma.go: the control word
: dma.go ( from to n ctrl ch -- ) \ start a transfer of n words
  swap to dma.c dma.ch >r r@ 8 + ! r@ 4 + ! r@ ! dma.c r> $C + ! ;

: dma>sm ( addr n ch sm -- )      \ n words from addr into the SM's TX FIFO
  over >r dup sm.txf swap sm.dreq r@ dma.ctrl $10 or
  rot drop >r swap r> r> dma.go ;
: sm>dma ( addr n ch sm -- )      \ n words from the SM's RX FIFO to addr
  over >r dup sm.rxf swap sm.dreq 4 + r@ dma.ctrl $40 or
  rot drop >r rot rot r> r> dma.go ;
: dma.wait ( ch sm -- )           \ until the channel is done; throw -24 if the
  begin over dma.busy? while      \ SM is stopped (it would never finish)
    dup sm.pio @ over sm.bit and 0= if #-24 throw then
  repeat 2drop ;
