\ pico2w-boot.frt: stored in the file system as boot.frt and run at power-up
\ by the Pico 2 W turnkey (fs.boot) unless a key is pressed within 2 s, on
\ the UART or USB (the turnkey starts the USB console first: core words,
\ core/words/usb-rp2350.s). make fs-tar / fs-flash and lib/pico2w-fs.frt put
\ it there with the CYW43439 files, cyw.frt and demo.frt.
\ cyw.frt and demo.frt (lib/pico2w-demo.frt: what the board does at power-up)
\ are each loaded into RAM unless already compiled into flash (e.g. >flash
\ fs.include cyw.frt >ram). Then demo runs, caught.
\ [if] [else] [then] and [undefined] are core words.

\ each file: from flash if compiled there, else loaded into RAM
[undefined] cyw.up [if] fs.include cyw.frt  [then]
[undefined] demo   [if] fs.include demo.frt [then]
' demo catch ?dup [if] s" demo failed: " type . cr [then]

\ last: the FAT (lib/fs-fat.frt, common/fat.md): its files join the fs words
\ and its boot.frt, if any, runs
[undefined] fs.fat-boot [if] fs.include fs-fat.frt [then]
fs.fat-boot
