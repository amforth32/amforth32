# SPDX-License-Identifier: GPL-3.0-only

# link to the next task block
.equ USER_LINK       ,   0*cellsize
# task status (0 = inactive) 
.equ USER_STATUS     ,   1*cellsize
# task word
.equ USER_XT         ,   2*cellsize
# task exception handler
.equ USER_HANDLER    ,   3*cellsize

# current loop index
.equ USER_LOOP_INDEX ,   4*cellsize
# current loop limit
.equ USER_LOOP_LIMIT ,   5*cellsize

# saved return stack pointer
.equ USER_RP         ,   6*cellsize
# saved data stack pointer
.equ USER_SP         ,   7*cellsize
# current leave stack pointer
# Note that USER_LP is unlike USER_RP/SP
# because it's actively used when the task is running.
.equ USER_LP         ,   8*cellsize
# saved instruction pointer
.equ USER_IP         ,   9*cellsize
# saved top of data stack
.equ USER_TOS        ,  10*cellsize

# task number base
.equ USER_BASE       ,  11*cellsize
# the task's switch point: the udefer pause (UDEFER), nop or mtpause;
# each task its own (multi-core.md), set with to, read with Udefer@
.equ USER_PAUSE      ,  12*cellsize

.if WANT_DEBUGGER == YES
.equ USER_DEBUG_BREAK,  13*cellsize
.equ USER_DEBUG_NEXT ,  14*cellsize
.endif

# locals frame pointer (reserved for locals, see locals.md)
# slots 13-14 stay reserved without WANT_DEBUGGER, so system slots
# are 0-15 in every build
.equ USER_FP         ,  15*cellsize

# pictured numeric output write position (hld): per task, into the task's
# own hold buffer (core/amforth32.s, USER_HLD0)
.equ USER_HLD        ,  16*cellsize

# the task's console: the udefers emit, emit?, key, key? (UDEFER)
.equ USER_EMIT       ,  17*cellsize
.equ USER_EMITQ      ,  18*cellsize
.equ USER_KEY        ,  19*cellsize
.equ USER_KEYQ       ,  20*cellsize

# slots 21-23 are spare for future system slots

.equ userarea_size, 32 * cellsize
.global userarea_size

# user-index range (user / UVAR): index i (0 <= i < USER_VARS) is at
# offset userarea_size - (i+1)*cellsize, i.e. 0 -> slot 31 ... 7 -> slot 24
.equ USER_VARS       ,  8
# lowest user-index offset (slot 24)
.equ USER_UBASE      ,  userarea_size - USER_VARS*cellsize

# the user-index range must lie above the highest system slot;
# a new system slot above USER_KEYQ must move this check to that slot
.if USER_UBASE <= USER_KEYQ
.error "user.inc: user-index range overlaps system user slots"
.endif
