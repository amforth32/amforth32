# transpiling core/src/debugger.f on 2026/12/29 23:06:59

# To support debugging of colon words (which is somewhat inconvenient in GDB),
# the interpreter is modified to allow interrupting the normal COLON word
# interpretation cycle after each word. This is achieved by designating a
# register as a `DEBUG` register (ARM: r6, RV: s7) and checking in each cycle if
# its value is 0. If not it indicates the currently running debug action that is
# interpreted by the debugger. This adds overhead of a single test and jump
# instruction to the normal interpreter cycle. All other overhead is incurred
# only when the debugger is activated. AmForth can be rebuilt with
# `WANT_DEBUGGER` set to `NO` to eliminate all debugger overhead (including
# code).
#
# One of the main goals was to allow writing the debugger in Forth for both
# convenience and portability. Consequently it is critical that the debugger
# word is executed normally (without further interruptions). Therefore the DEBUG
# register is cleared when entering the debugger word and restored when the
# debugger word exits (`exitd`).
#
# To enter the debugging regime, the word `break` sets up the `DEBUG` register
# which causes the interpreter to be interrupted in the following cycle (before
# executing next word). The debugger sends debugging information back to the
# terminal emulator (the data stack, backtrace and a short list of XTs to be
# executed next). The debug info lines are prefixed with `|D ` to enable
# post-processing on the host side (amforth-shell uses that). After sending the
# info the debugger then waits for input from the operator.
#
# Debugger interprets user input as follows:
# * `c` - continue, resume normal execution (until `break` is hit again)
# * `s` - step, executes single interpreter cycle and stops again
# * `n` - next, steps until the same `rstack` depth is reached again, for
# stepping through the current word without diving down into called words
# * `r` - return, steps until the current word is fully executed and returns to
# the calling word
# * any other input is evaluated as a Forth expression and the result is
# returned
#
# Step simply leaves the DEBUG hook in place and resumes interpreter for single
# cycle and stops again. Continue instead clears the debug hook so the
# interpreter resumes normal execution until it hits the `break` word again.
# Next and Return step repeatedly until `rdepth` is the same (Next) or one less
# (Return). Executing Forth expressions leaves the debugger in control.
# To indicate that debugger is in control it emits `#` as its prompt character,
# instead of `>` which indicates the interpreter is in control.
#
# The DEBUG register is controlled through the USER variable `debug.next`, which
# determines the next debug action by being the source of value to restore into
# the DEBUG register when the debugger word exits. Continue sets it to 0, which
# means the DEBUG register will be cleared when interpreter resumes. The other
# actions set it to a value representing the action (lowest 2 bits) and optional
# argument (highest 30 bits).
#
# `debug.break` is kind of a defer for the debugger word (but a user variable
# instead). It can be used to disable the debugger by setting it to 0. Words
# `+debug` and `-debug` do just that.

# testing words
# : tt ?dup if 1- recurse else 0 break then ;
# : fib
# break
# dup 2 <= if drop 1 exit then
# dup 1- recurse swap 1- 1- recurse +
# ;

# debug.next[1:0] denotes the next debug action, 0 means no action
# debug.next[31:2] is action specific argument value
# debug actions:

# ================================================================================
# 1 constant debug.step    \# ( -- n ) single step, no argument
# ================================================================================
CONSTANT "debug.step", DEBUGDOTSTEP, 0x1 /* ( -- n ) single step, no argument */
END DEBUGDOTSTEP
# ==================================================================================
# 2 constant debug.rdepth  \# ( -- n ) step until rdepth, argument is desired rdepth
# ==================================================================================
CONSTANT "debug.rdepth", DEBUGDOTRDEPTH, 0x2 /* ( -- n ) step until rdepth, argument is desired rdepth */
END DEBUGDOTRDEPTH

# ================================================================================
# :~ debugger \# ( -- ) implements debug actions
# ================================================================================
NOCOLON "debugger", DEBUGGER /* ( -- ) implements debug actions */
    # debug.next @ 2 and if \ is next action step until rdepth ?
    .word XT_DEBUG_NEXT, XT_FETCH, XT_TWO, XT_AND, XT_DOCONDBRANCH, 1f
        # debug.next @ 2 rshift rdepth < if
        .word XT_DEBUG_NEXT, XT_FETCH, XT_TWO, XT_RSHIFT, XT_RDEPTH, XT_LESS, XT_DOCONDBRANCH, 1f
            # (exitd) \ rdepth is more than desired, keep going
            .word XT_EXITD
        # then
1:  # then
    # 0 debug.next ! \ clear active action now that we have stopped
    .word XT_ZERO, XT_DEBUG_NEXT, XT_STORE
    # \ emit stack state
    # s" |D DS: " type .s cr
    STRING "|D DS: "
    .word XT_TYPE, XT_DOTS, XT_CR
    # s" |D RS: " type 1 .bt cr
    STRING "|D RS: "
    .word XT_TYPE, XT_ONE, XT_DOTBT, XT_CR
    # 5 1 .itc .ok .ready.debugger
    .word XT_DOLITERAL, 0x5, XT_ONE, XT_DOTITC, XT_PROMPTOK, XT_PROMPTREADYDEBUGGER
    # begin
2:      # \ receive input from user
        # debug_buf dup refill-buf-size accept cr \ ( s )
        .word XT_DEBUG_BUF, XT_DUP, XT_REFILL_BUF_SIZE, XT_ACCEPT, XT_CR
        # \ (c)ontinue - resume normal execution
        # 2dup s" c" compare not if 2drop
        .word XT_2DUP
        STRING "c"
        .word XT_COMPARE, XT_NOT, XT_DOCONDBRANCH, 3f, XT_2DROP
            # 0 debug.next ! (exitd) then
            .word XT_ZERO, XT_DEBUG_NEXT, XT_STORE, XT_EXITD
3:
        # \ (s)tep - single interpreter cycle
        # 2dup s" s" compare not if 2drop
        .word XT_2DUP
        STRING "s"
        .word XT_COMPARE, XT_NOT, XT_DOCONDBRANCH, 4f, XT_2DROP
            # debug.step debug.next ! (exitd) then
            .word XT_DEBUGDOTSTEP, XT_DEBUG_NEXT, XT_STORE, XT_EXITD
4:
        # \ (n)ext - step until we're back in the same word
        # 2dup s" n" compare not if 2drop
        .word XT_2DUP
        STRING "n"
        .word XT_COMPARE, XT_NOT, XT_DOCONDBRANCH, 5f, XT_2DROP
            # rdepth 2 lshift debug.rdepth or debug.next ! (exitd) then
            .word XT_RDEPTH, XT_TWO, XT_LSHIFT, XT_DEBUGDOTRDEPTH, XT_OR, XT_DEBUG_NEXT, XT_STORE, XT_EXITD
5:
        # \ (r)eturn - step until we're out of current word
        # 2dup s" r" compare not if 2drop
        .word XT_2DUP
        STRING "r"
        .word XT_COMPARE, XT_NOT, XT_DOCONDBRANCH, 6f, XT_2DROP
            # rdepth 1- 2 lshift debug.rdepth or debug.next ! (exitd) then
            .word XT_RDEPTH, XT_1MINUS, XT_TWO, XT_LSHIFT, XT_DEBUGDOTRDEPTH, XT_OR, XT_DEBUG_NEXT, XT_STORE, XT_EXITD
6:
        # \ ( s ) otherwise evaluate the expression and repeat
        # s" |D " type (evaluate) .ok .ready.debugger
        STRING "|D "
        .word XT_TYPE, XT_LPARENEVALUATERPAREN, XT_PROMPTOK, XT_PROMPTREADYDEBUGGER
    # again
    .word XT_DOBRANCH, 2b
    # ;d
    .word XT_EXITD

# ================================================================================
# : +debug \# ( -- ) enable debugger, break will interrupt execution
# ================================================================================
COLON "+debug", PLUSDEBUG /* ( -- ) enable debugger, break will interrupt execution */
    # ['] debugger debug.break ! ;
    .word XT_DOXLITERAL, XT_DEBUGGER, XT_DEBUG_BREAK, XT_STORE, XT_EXIT
END PLUSDEBUG

# ================================================================================
# : -debug \# ( -- ) disable debugger, break will do nothing
# ================================================================================
COLON "-debug", MINUSDEBUG /* ( -- ) disable debugger, break will do nothing */
    # 0 debug.break ! ;
    .word XT_ZERO, XT_DEBUG_BREAK, XT_STORE, XT_EXIT
END MINUSDEBUG
