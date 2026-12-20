\ pico2w-fs.frt: rebuild the Pico 2 W file system over the console (USB or
\ UART), without a debug probe, once the board runs AmForth:
\   amforth-shell.py --port <port> lib/pico2/pico2w-fs.frt
\ The same files under the same names as make fs-img + fs-flash (fs-root in
\ arm/ or rv/mcu/pico2/Makefile): the CYW43439 files and their licence
\ (from toolchain/cyw43-firmware, git-ignored, as make fs-root takes them), the
\ drivers, the PIO libraries and the editor (pio.frt, dma.frt, cyw-pio.frt,
\ fe.frt: not loaded at boot), demo.frt and boot.frt. #fsformat empties the
\ FAT first. Paths are relative to lib/pico2/ (the shell works in this file's
\ directory). About 340K: a minute and a half over USB.
\ The files go to the FAT (the fs hooks, lib/fs.frt; fs.use-boot points
\ them at the FAT). To keep other files, leave #fsformat out: #fsappend
\ replaces a file of the same name, as long as there is room (fs.free).
#fsformat
#fsappend ../../toolchain/cyw43-firmware/43439A0.bin
#fsappend ../../toolchain/cyw43-firmware/43439A0_btfw.bin
#fsappend ../../toolchain/cyw43-firmware/43439A0_clm.bin
#fsappend ../../toolchain/cyw43-firmware/nvram_rp2040.bin
#fsappend ../../toolchain/cyw43-firmware/LICENSE-permissive-binary-license-1.0.txt
#fsappend ./cyw.frt cyw.frt
#fsappend ./pico2-gpio.frt gpio.frt
#fsappend ./pico2-adc.frt adc.frt
#fsappend ../../examples/pico2/pico2w-temp.frt temp.frt
#fsappend ./pio.frt pio.frt
#fsappend ./pico2-dma.frt dma.frt
#fsappend ./cyw-pio.frt cyw-pio.frt
#fsappend ../fe.frt fe.frt
#fsappend ./pico2w-demo-lite.frt demo.frt
#fsappend ./pico2w-boot.frt boot.frt
fs.check
fs.dir
