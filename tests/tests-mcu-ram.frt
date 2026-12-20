\ tests/tests-mcu-ram.frt

\ Driver file for running tests on development boards whose flash
\ dictionary is read-only (e.g. core in flash, RAM dictionary only).
\ Same as tests/tests-mcu.frt but compiles into RAM: no >flash, and
\ without the repeated runs, which compile into flash.
\ This file is passed through CPP which writes the actual test file
\ to the build directory of the mcu being tested.

\ WARNING: some of the tests can run destructive operations,
\ so don't run against real MCUs without reviewing the tests.

\ CPP directive include will accept quoted arguements
\ but not unquoted ones. amforth-shell will accept both.
\ Remember to quote the included files in this file and
\ any files that are included by files in this file...

>ram

\ amforth-shell requires a modified tester
#include "tests/tester-mcu.frt"

\ output hardware and build information
s" TYPE DP " type dp hex. cr
hardware

\ The files that contain the tests. To comment out a
\ test file so that amforth-shell won't see it remember
\ to remove the # as well.

#include "tests/cpp-core-mcu.fr"
#include "tests/core2.fr"

\ Do not remove as required by awk processing script

s" TESTS FINISHED" type cr
