# SPDX-License-Identifier: GPL-3.0-only
# -----------------------------------------------------------------------------
  CODEWORD "compare", COMPARE /* ( c-addr1 u1 c-addr2 u2 -- n ) n is 0 if the strings are equal, -1 if string 1 is lower, 1 if it is higher (case-insensitive with WANT_IGNORECASE) */
# -----------------------------------------------------------------------------

.if WANT_IGNORECASE==1
.macro lowercase Register # Convert to lowercase.
  #    Hex Dec  Hex Dec
  # A  41  65   61  97  a
  # Z  5A  90   7A  122 z
  
  sltiu t4, \Register, 0x41
  bne t4, zero, 5f
    sltiu t4, \Register, 0x5B
    beq t4, zero, 5f
      addi \Register, \Register, 0x20    
5:
.endm
.endif

  mv t0, s3
  lw t1, 0(s4)
  lw t2, 4(s4)
  lw s3, 8(s4)
  addi s4, s4, 12

  # t6 = result if the common prefix is equal: compare u1 (t2) with u2 (t0)
  sltu t5, t2, t0
  sltu t6, t0, t2
  sub t6, t6, t5

  # t0 = min(u1, u2): characters to compare
  bgeu t2, t0, 2f
  mv t0, t2
  
2:beq t0, zero, 3f    # Any characters to compare left ?

  lbu t2, 0(t1)
.if WANT_IGNORECASE==1
  .print "INFO: Using IGNORECASE for word comparison"
  lowercase t2
.endif
  lbu t3, 0(s3)
.if WANT_IGNORECASE==1
  lowercase t3
.endif
  bne t2, t3, 1f
  
  addi t0, t0, -1
  addi t1, t1, 1
  addi s3,  s3,  1
  j 2b
  
1: sltu t5, t3, t2    # first difference: string 1 character lower ...
   sltu t6, t2, t3    # ... or higher
   sub s3, t6, t5     # n = -1 or 1
   j 4f

3: mv s3, t6          # common prefix equal: the lengths decide

4:
  NEXT

END COMPARE
