\ This is the driver file for running tests on QEMU.
\ This file is passed through CPP which writes the
\ actual test file to the build directory of the mcu being tested.
\ CPP directive include will accept quoted arguments only.

\ the tester itself
#include "tests/tester.frt"

#ifdef IRQ_HAMMER
#include "irq-hammer.frt"
#endif

s" TESTS STARTING" type cr

\ The files that contain the tests.
#include "tests/cpp-core.fr"
#include "tests/core2.fr"
#include "tests/pvalue.fr"
#include "tests/mtask.fr"
#include "tests/user.fr"
#include "tests/hld.fr"
#include "tests/condcomp.fr"
#include "tests/tpile.fr"
#include "tests/debugger.fr"
#include "tests/xdefer.fr"
#include "tests/udefer.fr"
#include "tests/hist.fr"
#include "lib/task-trace.frt"
#include "tests/task-trace.fr"

#if ( defined(TARGET_MPS2) || defined(TARGET_AN521) ) && !defined(IRQ_HAMMER)
#include "tests/fault.fr"
#endif

#if defined(TARGET_RVQEMU) && !defined(IRQ_HAMMER)
#include "tests/fault.fr"
#endif

#if ( defined(TARGET_MPS2) || defined(TARGET_AN521) || defined(TARGET_RVQEMU) ) && !defined(IRQ_HAMMER)
#include "tests/interrupts.fr"
#endif

#if ( defined(TARGET_MPS2) || defined(TARGET_AN521) ) && !defined(IRQ_HAMMER)
#include "tests/interrupts-arm-nested.fr"
#endif

#if defined(TARGET_RVQEMU) && !defined(IRQ_HAMMER)
#include "tests/interrupts-rv-nested.fr"
#endif

#if ( defined(TARGET_RVQEMU) || defined(TARGET_AN521) ) && defined(HARTN) && HARTN > 1 && !defined(IRQ_HAMMER)
#include "tests/hart.fr"
#endif

\ Do not remove as required by awk processing script
s" TESTS FINISHED" type cr
