\ # SPDX-License-Identifier: GPL-3.0-only

(   
    THROW restores the stack state to what it was when catch started executing.
    The DS will have the same depth but the contents will have been modified
    by the XT executed by CATCH. THROW pushes n on top of the restored DS.
)
: throw \# ( k*x n -- k*x | i*x n ) if n !=0 jump to just after corresponding CATCH
    ?dup if             ( n )   \ 0 THROW is no-op
{{ .if WANT_DEBUGGER == YES }}
        in-isr? @ 0= if
            (debug-off)         \ suspend stepping during unwind
        then
{{ .endif }}
{{ .if WANT_THROWTXT == YES }}
        in-isr? @ 0= if
            task.save           \ save task state to UA
        then
{{ .endif }}
        handler @ ?dup if   \ handled throw
            rp!             ( n )   \ restore RSP to return to
            r> handler !    ( n )   \ restore previous HANDLER
            r> swap >r      ( dsp ) \ swap previous DSP with n
            sp!             ( xt )  \ DS restored, now the executed xp is on top
            drop            ( )     \ drop the xp
            r>              ( n )   \ restore the exception number
            \ Return to the caller of CATCH because RS is restored
            \ to the state that existed when CATCH began execution
{{ .if WANT_DEBUGGER == YES }}
            in-isr? @ 0= if
                handler @ if
                    (exit-debug) \ caught by user catch: restore DEBUG and exit to caller
                then
                0 debug.next !   \ uncaught (unwound to quit): stop stepping
            then
{{ .endif }}
        else    \ unhandled throw
{{ .if WANT_THROWTXT == YES }}
            dup trace.save
{{ .endif }}
            in-isr? @ if
                isr.disarm if isr# trap- then
                drop (exiti)
            then
{{ .if WANT_DEBUGGER == YES }}
            0 debug.next !
{{ .endif }}
            \ if not the operator mark failed, unlink from ring, and switch to next task
            operator? not if
                task.failed up@ symbol USER_STATUS + !
                up@ task.next if up@ suspend task.load then
            then
        then
    then ;
