# SPDX-License-Identifier: GPL-3.0-only
# a user defer: each task its own (core/user.inc USER_PAUSE); set with
# to (single, multi), not is; read with  ['] pause >body @ Udefer@
UDEFER "pause", PAUSE, XT_NOP /* ( -- ) multitasking: task switch point */
END PAUSE
