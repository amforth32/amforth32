# SPDX-License-Identifier: GPL-3.0-only

ENVIRONMENT "cpu", CPU /* ( -- addr u ) string with cpu identifier */
    STRING "RP2350 Hazard3 RV32IMAC"
    .word XT_EXIT
END CPU

ENVIRONMENT "build-type", BUILD_TYPE /* ( -- addr u ) string with build type */
    STRING "ASM"
    .word XT_EXIT
END BUILD_TYPE
