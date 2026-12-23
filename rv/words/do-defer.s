# SPDX-License-Identifier: GPL-3.0-only
NOCODE "(defer)", DODEFER
  lw s1,0(s1)
  lw s1,0(s1)
  j DO_EXECUTE
  NEXT 
END DODEFER

# (udefer): the runtime of a user defer (UDEFER, core/macros.inc). The
# body holds a user area offset: the xt is in the running task's slot.
NOCODE "(udefer)", DOUDEFER
  lw t0, 0(s1)        # the offset
  add t0, t0, s6      # in this task's user area (UP)
  lw s1, 0(t0)        # the xt
  j DO_EXECUTE
END DOUDEFER

# CODEWORD "odd" , ODD

#   lw s1,0(s1)
#   j DO_EXECUTE

#   NEXT
# END ODD

# CONSTANT "pfa.odd", PFADOTODD , PFA_ODD 
# END PFADOTODD
