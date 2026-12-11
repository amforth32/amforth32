\ pico2w-ap.frt: advertise a Wi-Fi network with a name you choose
\ (Pico 2 W). The network is open and only sends beacons: it shows up
\ in a phone's or laptop's Wi-Fi list, but nothing answers a device
\ that tries to join it.
\
\ Needs lib/cyw.frt loaded and the chip up: boot.frt's demo does both
\ (or: fs.include cyw.frt  cyw.up).
\
\   advertise MyPico          \ network "MyPico" on channel 6
\   s" My Pico" 11 cyw.wl.ap  \ a name with spaces, channel 11
\   unadvertise               \ stop
\
\ The radio starts on country XX (worldwide): channels 1-11.
\ s" GB" cyw.wl.country! sets another country; cyw.wl.channels. lists
\ the channels allowed now. Names are 1 to 32 characters.

6 constant ap.channel

: advertise ( "name" -- )  \ advertise the next word of input as a network
  parse-name  dup 0= if 2drop -16 throw then      \ no name given
  dup 32 > if 2drop -24 throw then                \ too long for an SSID
  cyw.wl.up? 0= if cyw.wl.up then                 \ radio up (CLM, country)
  ap.channel cyw.wl.ap
  ." advertising on channel " ap.channel . cr ;

: unadvertise ( -- )  \ stop advertising
  cyw.wl.ap.off ;
