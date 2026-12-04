# SPDX-License-Identifier: GPL-3.0-only
NOCODE "(value)", DOVALUE
  savetos
  lw s3,0(s1)
  lw s3,0(s3)
  NEXT
END DOVALUE
