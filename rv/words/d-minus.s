# SPDX-License-Identifier: GPL-3.0-only
#------------------------------------------------------------------------------
  CODEWORD  "d-", DMINUS /* ( d1 d2 -- d3 ) d3 = d1 - d2 */
#------------------------------------------------------------------------------
  lw   t0, 8(s4)          # d1 low
  lw   t1, 0(s4)          # d2 low
  lw   t2, 4(s4)          # d1 high
  sltu t3, t0, t1         # borrow
  sub  t0, t0, t1         # low difference
  sub  s3, t2, s3         # high difference (d2 high is TOS)
  sub  s3, s3, t3
  sw   t0, 8(s4)
  addi s4, s4, 8
  NEXT
END DMINUS
