\ pico2w-demo-full.frt: the full power-up demo of the Pico 2 W (the default
\ is pico2w-demo-lite.frt, the LED only). Stored as demo.frt by
\ make uf2 DEMO_SRC=../../../lib/pico2/pico2w-demo-full.frt; boot.frt loads it and
\ runs demo.
\
\ Task slots (TASKN 8):
\   0  operator      the prompt (UART and USB)
\   1  usb.task#     USB console                        usb.start (turnkey)
\   2  led.task#     LED blinks at 2 Hz                 led.on   cyw.frt
\   3  cyw.wl.task#  reads the chip's Wi-Fi frames      wifi.on  (below)
\   4  temp.task#    temperature in the BT advert       temp.on  temp.frt
\   5-7              free
\ show.tasks lists them at the prompt. Each start word does nothing if its
\ task is already running, so demo can be run again safely.
\
\ Bluetooth: advert "AmForth 26.7C", the chip temperature, every 2 s.
\ Wi-Fi: WPA2 network "AmForth", passphrase "amforth32" (a demo passphrase:
\ anyone reading this knows it), channel 6. A device can join but gets no
\ address yet (no IP stack).

[undefined] temp.on [if] fs.include temp.frt [then]

: chip.on ( -- )  \ chip and Bluetooth up, advertising "AmForth"; once after reset
  cyw.up? if exit then
  cyw.lock release   \ nothing holds it yet (RAM is cleared at reset)
  cyw.up  cyw.wifi.drain  cyw.bt.up
  cyw.hci.reset cyw.hci.done drop  cyw.le.adv-on drop ;

: wifi.on ( -- )  \ WPA2 network; its frames are read by task 3 (cyw.wl.task#),
                  \ which cyw.wl.ap.wpa2 starts
  cyw.wl.task# task.active? if exit then
  cyw.wl.up  s" AmForth" s" amforth32" 6 cyw.wl.ap.wpa2 ;
: wifi.off ( -- )  cyw.wl.ap.off ;   \ network down, task 3 stopped

: demo ( -- )  \ power-up demo
  chip.on        \ chip and Bluetooth
  led.on         \ task 2: LED
  temp.on        \ task 4: temperature advert
  wifi.on ;      \ task 3: WPA2 network
