# SPDX-License-Identifier: GPL-3.0-only

CODEWORD "hart#", HARTNUM /* ( -- h ) the number of the hart running this, as task# */
     savetos
     HART_BLOCK t0                  # (block - HARTS) / hart_size: from the
     la      t1, RAM_lower_HARTS    # block, not mhartid, so hart# means the
     sub     t0, t0, t1             # same where the number comes from
     li      t1, hart_size          # elsewhere (Arm: SIO CPUID)
     divu    s3, t0, t1
     NEXT
END HARTNUM
