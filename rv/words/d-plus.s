# SPDX-License-Identifier: GPL-3.0-only
#------------------------------------------------------------------------------
  CODEWORD "d+", DPLUS /* ( d1 d2 -- d3 ) d3 = d1 + d2 */
#------------------------------------------------------------------------------
  lw   t0, 8(s4)          # d1 low
  lw   t1, 0(s4)          # d2 low
  lw   t2, 4(s4)          # d1 high
  add  t1, t0, t1         # low sum
  sltu t0, t1, t0         # carry
  add  s3, t2, s3         # high sum (d2 high is TOS)
  add  s3, s3, t0
  sw   t1, 8(s4)
  addi s4, s4, 8
  NEXT
END DPLUS
