# SPDX-License-Identifier: GPL-3.0-only

#------------------------------------------------------------------------------
  CODEWORD  "s>d", S2D /* ( n -- d ) converts n to double cell d (MSB cell is higher in the stack) */
#------------------------------------------------------------------------------
  savetos
  srai s3, s3, 31    # Turn MSB into 0xffffffff or 0x00000000
  NEXT
END S2D

#------------------------------------------------------------------------------
  CODEWORD  "ud/mod", UDSLASHMOD /* ( ud1 ud2 -- ud3 ud4 ) ud3 remainder, ud4 quotient of ud1 / ud2 */
#------------------------------------------------------------------------------
  # ( DividendL DividendH DivisorL DivisorH -- RemainderL RemainderH QuotientL QuotientH )
  #   8(s4)     4(s4)     0(s4)    TOS      -- 8(s4)      4(s4)      0(s4)     TOS
  lw   t4, 0(s4)          # divisor low
  mv   t5, s3             # divisor high
  or   t6, t4, t5
  bnez t6, 1f
  throw EDIVZ
1:lw   t0, 8(s4)          # dividend low  -> quotient low
  lw   t1, 4(s4)          # dividend high -> quotient high
  li   t2, 0              # remainder low
  li   t3, 0              # remainder high
  li   s3, 64             # 64 steps; TOS is the counter
2:# shift remainder:quotient left by one bit (remainder stays below 2^64)
  srli t6, t2, 31
  slli t3, t3, 1
  or   t3, t3, t6
  srli t6, t1, 31
  slli t2, t2, 1
  or   t2, t2, t6
  srli t6, t0, 31
  slli t1, t1, 1
  or   t1, t1, t6
  slli t0, t0, 1
  # remainder >= divisor ?
  bltu t5, t3, 3f         # high part decides
  bltu t3, t5, 4f
  bltu t2, t4, 4f         # high equal: low part decides
3:sltu t6, t2, t4         # borrow
  sub  t2, t2, t4
  sub  t3, t3, t5
  sub  t3, t3, t6
  ori  t0, t0, 1          # quotient bit
4:addi s3, s3, -1
  bnez s3, 2b
  mv   s3, t1             # quotient high
  sw   t0, 0(s4)          # quotient low
  sw   t3, 4(s4)          # remainder high
  sw   t2, 8(s4)          # remainder low
  NEXT
END UDSLASHMOD

#------------------------------------------------------------------------------
  CODEWORD  "d0<", DZEROLESS /* ( d -- f ) f = d < 0 */
#------------------------------------------------------------------------------
  addi s4, s4, 4
  srai s3, s3, 31    # Turn MSB into 0xffffffff or 0x00000000
  NEXT
END DZEROLESS

#------------------------------------------------------------------------------
  CODEWORD  "d0=", DZEROEQUAL /* ( d -- f ) f = d == 0 */
#------------------------------------------------------------------------------
  lw t0, 0(s4)
  addi s4, s4, 4
  or s3, s3, t0
  seqz s3, s3        # 1 if d is zero
  neg s3, s3         # -> -1 (true) or 0
  NEXT
END DZEROEQUAL


