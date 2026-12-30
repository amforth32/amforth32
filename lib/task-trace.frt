\ SPDX-License-Identifier: GPL-3.0-only
\ task-trace.frt: the backtrace of any task, also one that is in its
\ hart's round. amforth32 (core/words/mtask-common.s: task.bt -task
\ +task task.active?), Forth-2012 otherwise. RAM or flash.
\
\   5 task.trace     \ BT: ms+7 1388 ip.task+8   (task 5 waiting in ms)
\
\ The core's task.bt prints a task's saved instruction pointer and return
\ stack, but refuses a task in the round (ETACTV): it could move while
\ printed (emit may pause). task.trace takes the task out of its ring for
\ the print (-task) and puts it back (+task), also when the print throws.
\ Out of the ring is only a skipped turn: the task goes on where it was.
\ A task already suspended is just printed. The running task cannot be
\ traced: -task refuses it (for task 0, the prompt's, with ENTASK): ask
\ another task, or use the prompt.
\ Mind: +task puts the task back after its ring's head, so the order of
\ turns may change; nothing here depends on it.
\ Made from the scratch word hb (amchess.md step 5c), without its layout
\ constants. A core task.bt that reads any task not running would make
\ this unnecessary (a core change: proposed, not made).

: task.bt.of ( n-task -- n-task ) dup task.bt ;

: task.trace ( n-task -- ) \ task.bt of task n, out of its ring meanwhile
    dup task.active? 0= if task.bt exit then
    dup -task
    ['] task.bt.of catch
    swap +task throw ;
