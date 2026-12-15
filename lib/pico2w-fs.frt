\ pico2w-fs.frt: rebuild the Pico 2 W file system over the console (USB or
\ UART), without a debug probe, once the board runs AmForth:
\   amforth-shell.py --port <port> lib/pico2w-fs.frt
\ The same files under the same names as make fs-tar + fs-flash (fs-root in
\ arm/ or rv/mcu/pico2/Makefile): the CYW43439 files and their licence
\ (from toolchain/cyw43-firmware, git-ignored, as make fs-root takes them), the
\ drivers, demo.frt and boot.frt. #fsformat erases everything first. Paths
\ are relative to lib/ (the shell works in this file's directory). About
\ 310K: a minute and a half over USB, two over the UART.
\ To keep other files, leave #fsformat out: #fsappend adds a newer entry of
\ each name (the newest wins), as long as there is room (fs.free).
\ The block file blocks.fb (256 blank blocks, 256K) goes first, made on the
\ board by pico2-blocks.frt: it must start the file system (common/blocks.md).
#fsformat
#include pico2-blocks.frt
$100 blk.make                     \ 256 blocks (not #256: # starts a directive)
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
#fsappend ./pico2w-boot.frt boot.frt
fs.check
fs.dir
