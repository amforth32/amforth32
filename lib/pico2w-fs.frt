\ pico2w-fs.frt: rebuild the Pico 2 W file system over the console (USB or
\ UART), without a debug probe, once the board runs AmForth:
\   amforth-shell.py --port <port> lib/pico2w-fs.frt
\ The same files under the same names as make fs-tar + fs-flash (fs-root in
\ arm/ or rv/mcu/pico2/Makefile): the CYW43439 files and their licence
\ (from toolchain/cyw43-firmware, git-ignored, as make fs-root takes them), the
\ drivers, the PIO libraries (pio.frt, dma.frt, cyw-pio.frt: not loaded at
\ boot), demo.frt and boot.frt. #fsformat erases everything first. Paths
\ are relative to lib/ (the shell works in this file's directory). About
\ 290K: a minute and a half over USB, two over the UART.
\ The files go to the file system in use (the fs hooks, lib/fs.frt): the
\ FAT when the board booted from it (fs.use-boot), else the tar. To keep
\ other files, leave #fsformat out: #fsappend replaces a file of the same
\ name (tar: a newer entry, the newest wins), as long as there is room
\ (fs.free). #fsformat erases that file system only: the FAT area, or the
\ tar area (fs.start .. fs.end) (common/fat.md, F9).
#fsformat
#fsappend ../toolchain/cyw43-firmware/43439A0.bin
#fsappend ../toolchain/cyw43-firmware/43439A0_btfw.bin
#fsappend ../toolchain/cyw43-firmware/43439A0_clm.bin
#fsappend ../toolchain/cyw43-firmware/nvram_rp2040.bin
#fsappend ../toolchain/cyw43-firmware/LICENSE-permissive-binary-license-1.0.txt
#fsappend ./cyw.frt cyw.frt
#fsappend ./pico2-gpio.frt gpio.frt
#fsappend ./pico2-adc.frt adc.frt
#fsappend ../examples/pico2w-temp.frt temp.frt
#fsappend ./pio.frt pio.frt
#fsappend ./pico2-dma.frt dma.frt
#fsappend ./cyw-pio.frt cyw-pio.frt
#fsappend ./pico2w-demo.frt demo.frt
#fsappend ./pico2w-boot.frt boot.frt
fs.check
fs.dir
