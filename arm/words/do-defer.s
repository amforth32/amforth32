NOCODE "(defer)", DODEFER
  ldr FW, [FW]
  ldr FW, [FW]
  b DO_EXECUTE
END DODEFER

@ (udefer): the runtime of a user defer (UDEFER, core/macros.inc). The
@ body holds a user area offset: the xt is in the running task's slot.
NOCODE "(udefer)", DOUDEFER
  ldr FW, [FW]        @ the offset
  add FW, FW, UP      @ in this task's user area
  ldr FW, [FW]        @ the xt
  b DO_EXECUTE
END DOUDEFER
