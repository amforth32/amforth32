\ pico2w-boot.frt: stored in the file system as boot.frt and run at power-up
\ by the Pico 2 W turnkey (fs.boot) unless a key is pressed within 2 s.
\ make fs-tar / fs-flash put it there with the CYW43439 files, cyw.frt and
\ usb.frt (lib/pico2-usb.frt).

fs.include cyw.frt
demo
fs.include usb.frt
usb.start
