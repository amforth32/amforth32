@ -----------------------------------------------------------------------------
  CODEWORD "compare", COMPARE  /* ( c-addr1 u1 c-addr2 u2 -- n ) n is 0 if the strings are equal, -1 if string 1 is lower, 1 if it is higher (case-insensitive with WANT_IGNORECASE) */
@ -----------------------------------------------------------------------------
  bl compare
NEXT

.if WANT_IGNORECASE==1
.macro lowercase Register @ Ein Zeichen in einem Register wird auf Lowercase umgestellt.
  @    Hex Dec  Hex Dec
  @ A  41  65   61  97  a
  @ Z  5A  90   7A  122 z
  cmp \Register, #0x41
  blo 5f
  cmp \Register, #0x5B
  it lo
  addlo \Register, #0x20
5:  
.endm
.endif

compare:

  poptos r1  @ Length of second string
  popnos r0  @ Length of first  string

  @ r4 = result if the common prefix is equal: compare the lengths
  movs r4, #0
  cmp r0, r1
  itt hi
  movhi r4, #1     @ first string longer: 1, and only u2 characters to compare
  movhi r0, r1
  it lo
  mvnlo r4, #0     @ first string shorter: -1 (r0 = u1 is already the shorter)

   popnos r1  @ Address of first string.
                   @ TOS contains address of second string.

   @ How many characters to compare left ? (forwards: the first difference decides)
2: cmp r0, #0
   beq 3f

     subs r0, #1
     ldrb r2, [r1], #1
     ldrb r3, [TOS], #1

.if WANT_IGNORECASE==1
  .print "INFO: Using IGNORECASE for word comparison"
     lowercase r2
     lowercase r3
.endif

     cmp r2, r3
     beq 2b

     @ First difference: these characters decide
     ite hi
     movhi TOS, #1     @ string 1 character higher
     mvnls TOS, #0     @ string 1 character lower: -1
     bx lr

3: @ Common prefix equal: the lengths decide
   mov TOS, r4
   bx lr

END COMPARE
