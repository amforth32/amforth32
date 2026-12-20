# SPDX-License-Identifier: GPL-3.0-only
#
# FAT area bounds (common/fat.md), as core/words/fs.s for the file system
# area. The values come from the linker (FATFLASH in pico2.ld).

CONSTANT "fat.start", FAT_START, fat.start /* ( -- addr ) start of the FAT area */
END FAT_START

CONSTANT "fat.end", FAT_END, fat.end /* ( -- addr ) end of the FAT area (first address after it) */
END FAT_END
