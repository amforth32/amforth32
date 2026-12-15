\ pico2w-fs.frt: rebuild the Pico 2 W file system over the console (USB or
\ UART), without a debug probe, once the board runs AmForth:
\   amforth-shell.py --port <port> lib/pico2w-fs.frt
\ The same files under the same names as make fs-tar + fs-flash (fs-root in
\ arm/ or rv/mcu/pico2/Makefile): the CYW43439 files and their licence
\ (from toolchain/cyw43-firmware, git-ignored, as make fs-root takes them), the
\ drivers, demo.frt, fs-fat.frt and boot.frt. #fsformat erases everything first. Paths
\ are relative to lib/ (the shell works in this file's directory). About
\ 310K: a minute and a half over USB, two over the UART.
\ To keep other files, leave #fsformat out: #fsappend adds a newer entry of
\ each name (the newest wins), as long as there is room (fs.free).
\ Formatting (the #fsformat below) erases the file system area only
\ (fs.start .. fs.end), not the FAT area below it (common/fat.md).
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
#fsappend ./pico2w-demo.frt demo.frt
#fsappend ./fs-fat.frt fs-fat.frt
#fsappend ./pico2w-boot.frt boot.frt
fs.check
fs.dir
