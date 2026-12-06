# SPDX-License-Identifier: GPL-3.0-only
#
# File system area bounds (filesys.md). The values come from the linker
# (core/amforth32.ld); both are 0 on targets without an area.
# The fs. words themselves are prototyped in lib/fs.frt.

CONSTANT "fs.start", FS_START, fs.start /* ( -- addr ) start of the file system area */
END FS_START

CONSTANT "fs.end", FS_END, fs.end /* ( -- addr ) end of the file system area (first address after it) */
END FS_END
