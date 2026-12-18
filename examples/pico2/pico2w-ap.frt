\ pico2w-ap.frt: advertise a Wi-Fi network with a name you choose
\ (Pico 2 W), open or WPA2. A device can join (WPA2: with the passphrase),
\ but there is no IP stack yet: it gets no address ("no internet").
\ Its frames are read and dropped by task 3 while the network is up.
\
\ Needs lib/pico2/cyw.frt loaded and the chip up: the power-up demo does both
\ (or: fs.include cyw.frt  cyw.up).
\
\   advertise MyPico                \ open network "MyPico" on channel 6
\   advertise.wpa2 MyPico secret99  \ WPA2, passphrase secret99 (8-63 chars)
\   s" My Pico" 11 cyw.wl.ap        \ a name with spaces, channel 11
\   who                             \ devices joined now, and the event log
\   unadvertise                     \ stop
\
\ The radio starts on country XX (worldwide): channels 1-11.
\ s" GB" cyw.wl.country! sets another country; cyw.wl.channels. lists
\ the channels allowed now. Names are 1 to 32 characters.

6 constant ap.channel

: ap.name ( "name" -- c-addr u )  \ the next word of input, 1 to 32 characters
  parse-name  dup 0= if 2drop #-16 throw then      \ no name given
  dup #32 > if 2drop #-24 throw then ;              \ too long for an SSID
: ap.radio ( -- )  cyw.wl.up? 0= if cyw.wl.up then ;   \ radio up (CLM, country)
: ap.done ( -- )  ." advertising on channel " ap.channel . cr ;

: advertise ( "name" -- )  \ advertise the next word of input as an open network
  ap.name  ap.radio  ap.channel cyw.wl.ap  ap.done ;
: advertise.wpa2 ( "name" "passphrase" -- )  \ the same, WPA2
  ap.name  parse-name  ap.radio  ap.channel cyw.wl.ap.wpa2  ap.done ;
: who ( -- )  \ devices joined now; the last events (ms, event, reason, MAC)
  ." joined:" cr  cyw.wl.clients.  ." events:" cr  cyw.wl.log. ;

: unadvertise ( -- )  \ stop advertising
  cyw.wl.ap.off ;
