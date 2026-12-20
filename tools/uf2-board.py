#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-only
"""Split a read-back of a Pico 2 W's QSPI flash (make uf2-board) into the
ranges a UF2 must write so that another board starts as this one did:

  core.bin  from the start of the flash through the last page that is not
            erased below the pvalue arenas (the image, the first-boot page,
            the flash dictionary), plus one erased page after it (warm
            looks for it: the end of the flash dictionary)
  pv.bin    the pvalue arenas (dp.flash and the other pvalues), whole
  fat.bin   the FAT area, whole (the files, boot.frt)

Whole ranges, erased parts included: a UF2 writes only the blocks it holds,
so a used board would keep old data in any gap.

usage: uf2-board.py BOARD_BIN PV_OFF FAT_OFF OUTDIR
  PV_OFF, FAT_OFF: offsets in BOARD_BIN of the pvalue arenas and the FAT
  area (the FAT runs to the end of BOARD_BIN)."""
import os, sys

PAGE = 4096
src, pv_off, fat_off, out = sys.argv[1], int(sys.argv[2], 0), int(sys.argv[3], 0), sys.argv[4]
d = open(src, 'rb').read()
if len(d) <= fat_off or pv_off >= fat_off or pv_off % PAGE or fat_off % PAGE:
    sys.exit('uf2-board.py: bad offsets for %s (%d bytes)' % (src, len(d)))
erased = b'\xff' * PAGE
last = max((p for p in range(0, pv_off, PAGE) if d[p:p + PAGE] != erased), default=-PAGE)
end = last + 2 * PAGE
if end > pv_off:
    sys.exit('uf2-board.py: the flash dictionary reaches the pvalue arenas')
os.makedirs(out, exist_ok=True)
open(os.path.join(out, 'core.bin'), 'wb').write(d[:end])
open(os.path.join(out, 'pv.bin'), 'wb').write(d[pv_off:fat_off])
open(os.path.join(out, 'fat.bin'), 'wb').write(d[fat_off:])
print('core.bin 0..0x%x (%d bytes, last page in use at 0x%x), pv.bin %d bytes, fat.bin %d bytes'
      % (end, end, last, fat_off - pv_off, len(d) - fat_off))
