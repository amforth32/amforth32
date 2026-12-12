\ pico2w-boot.frt: stored in the file system as boot.frt and run at power-up
\ by the Pico 2 W turnkey (fs.boot) unless a key is pressed within 2 s.
\ make fs-tar / fs-flash put it there with the CYW43439 files, cyw.frt and
\ usb.frt (lib/pico2-usb.frt).
\ Each of cyw.frt, usb.frt and demo.frt (lib/pico2w-demo.frt: what the board
\ does at power-up) is loaded into RAM only if it is not already compiled
\ into flash (e.g. >flash fs.include cyw.frt >ram). Then demo runs, caught;
\ demo starts the USB console first, and boot.frt starts it if demo failed.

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

\ each file: from flash if compiled there, else loaded into RAM
[undefined] cyw.up    [if] fs.include cyw.frt  [then]
[undefined] usb.start [if] fs.include usb.frt  [then]
[undefined] demo      [if] fs.include demo.frt [then]
' demo catch ?dup [if] s" demo failed: " type . cr [then]
usb.started? 0= [if] usb.start [then]   \ demo starts USB; this if demo failed
