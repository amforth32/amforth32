# SPDX-License-Identifier: GPL-3.0-only
# Memory access

# -----------------------------------------------------------------------------
  CODEWORD  "fill", FILL  /* ( addr u c -- ) store byte c in u bytes from addr */
# -----------------------------------------------------------------------------
/*
 6.1.1540 FILL CORE ( c-addr u char -- ) If u is greater than zero, store char in each of u consecutive characters of memory beginning at c-addr.
*/
  lw   t1, 0(s4)        # u
  lw   t0, 4(s4)        # addr
  beqz t1, 2f
  add  t1, t0, t1       # end = addr + u
1:sb   s3, 0(t0)        # c is TOS
  addi t0, t0, 1
  bne  t0, t1, 1b
2:lw   s3, 8(s4)        # drop 3
  addi s4, s4, 12
  NEXT
END FILL

# -----------------------------------------------------------------------------
  CODEWORD  "+!", PLUSSTORE /* ( n addr -- ) [addr] = [addr] + n; add n to the word at addr */
# -----------------------------------------------------------------------------
  lw t0, 0(s4)
    lw t1, 0(s3)
    add t0, t0, t1
    sw t0, 0(s3)
  lw s3, 4(s4)
  addi s4, s4, 8
  NEXT
END PLUSSTORE

# -----------------------------------------------------------------------------
  CODEWORD  "c@", CFETCH /* ( addr -- c ) c = byte([addr]); load byte at addr */
# -----------------------------------------------------------------------------
  lbu s3, 0(s3)
  NEXT
END CFETCH

# -----------------------------------------------------------------------------
  CODEWORD  "c!", CSTORE /* ( c addr -- ) [addr] = byte(c); store byte c to addr */
# -----------------------------------------------------------------------------
  lw t0, 0(s4)
  sb t0, 0(s3)
  lw s3, 4(s4)
  addi s4, s4, 8
  NEXT
END CSTORE

# -----------------------------------------------------------------------------
  CODEWORD  "h@", HFETCH /* ( addr -- x ) x = half([addr]); load halfword at addr */
# -----------------------------------------------------------------------------
  lhu s3, 0(s3)
  NEXT
END HFETCH

# -----------------------------------------------------------------------------
  CODEWORD  "h!", HSTORE /* ( x addr -- ) [addr] = half(x); store halfword x to addr */
# -----------------------------------------------------------------------------
  lw t0, 0(s4)
  sh t0, 0(s3)
  lw s3, 4(s4)
  addi s4, s4, 8
  NEXT
END HSTORE
