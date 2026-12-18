\ pico2w-demo-lite.frt: what the Pico 2 W does at power-up: blink the LED,
\ nothing else. make fs-img / uf2 store it as demo.frt (the default);
\ boot.frt loads it and runs demo. With Bluetooth, temperature and Wi-Fi:
\ make uf2 DEMO_SRC=../../../lib/pico2/pico2w-demo-full.frt, or a file of your own
\ (it must define demo).
\
\ Task slots (TASKN 8):
\   0  operator      the prompt (UART and USB)
\   1  usb.task#     USB console              usb.start (turnkey)
\   2  led.task#     LED blinks at 2 Hz       led.on, cyw.frt
\   3-7              free
\ show.tasks lists them at the prompt.

: demo ( -- )                     \ power-up demo; safe to run again
  led.task# task.active? if exit then
  cyw.up? 0= if cyw.lock release then \ held after a reset if cyw.frt is in flash
  led.on ;                        \ chip up, LED task
