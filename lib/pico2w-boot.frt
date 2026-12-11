\ pico2w-boot.frt: stored in the file system as boot.frt and run at power-up
\ by the Pico 2 W turnkey (fs.boot) unless a key is pressed within 2 s.
\ make fs-tar / fs-flash put it there with the CYW43439 files, cyw.frt and
\ usb.frt (lib/pico2-usb.frt).
\ cyw.frt and usb.frt are loaded (into RAM) only if demo is not defined:
\ with both compiled into flash (>flash fs.include cyw.frt fs.include
\ usb.frt >ram) the boot just runs demo and usb.start.

\ [if] [else] [then] from lib/condcomp.frt (the core has [defined] only)
: parse-next  ( -- addr len )
  begin parse-name dup 0> if exit then 2drop refill drop again ;
: skip-if-block  ( -- )
  1 >r
  begin
    parse-next
    2dup s" [if]"   compare 0= if 2drop r> 1+ >r then
    2dup s" [then]" compare 0= if 2drop r> 1- dup >r 0= if rdrop exit then then
    2dup s" [else]" compare 0= if 2drop r@ 1 = if rdrop exit then then
    2drop
  again ;
: [then] ; immediate
: [else] skip-if-block ; immediate
: [if]   0= if skip-if-block then ; immediate

\ cyw.frt / usb.frt: from flash if compiled there, else loaded into RAM
[undefined] demo [if] fs.include cyw.frt fs.include usb.frt [then]
demo
usb.start
