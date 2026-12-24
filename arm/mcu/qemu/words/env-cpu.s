
ENVIRONMENT "cpu", CPU /* ( -- addr u ) string with cpu identifier */
.if TARGET_VIRT == YES
  STRING "CORTEX-A15"
.elseif TARGET_AN521 == YES
  STRING "CORTEX-M33"
.else
  STRING "CORTEX-M4"
.endif
  .word XT_EXIT
END CPU
