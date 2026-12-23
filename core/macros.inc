# SPDX-License-Identifier: GPL-3.0-only

# Using macro unique suffixes (\@) where possible to avoid label conflicts
# with code invoking the macros. Use the .L convention for the local labels
# so that the assembler excludes them from the symbol table.
# Using large numeric numbers for wordlist chaining to avoid conflicts
# with numeric labels elsewhere in the code.
# Make sure the numbers used here (9996-9999) are not used anywhere else.

# start of flash dictionary. The 0 is the stop marker.
.macro STARTDICTNOPFA
  # .text should aready be in section amforth
  .p2align 2,0x55
VE_NOP: .word 0
9996: # no-wordlist
9997: # arch-wordlist
9998: # environment
9999: # forth-wordlist
# Inject a NOP word as the first entry in the dictionary.
        .word 0
        .byte .Lname_end\@ - .Lname_start\@
.Lname_start\@:
        .ascii "nop"
.Lname_end\@:
        .p2align 2,0xAA
XT_NOP: .word PFA_NOP
.endm

# save the beginning of the wordlists
.macro ENDDICT
VALUE "arch-wordlist", ARCH_WORDLIST, 9997b
END ARCH_WORDLIST
VALUE "environment", ENVIRONMENT, 9998b
END ENVIRONMENT
CONSTANT "core-wordlist", CORE_WORDLIST, core_wordlist
END CORE_WORDLIST
CONSTANT "no-wordlist", NO_WORDLIST, no_wordlist
END NO_WORDLIST
# forth-wordlist needs to be the last of the compiled words
PVALUE "forth-wordlist", FORTH_WORDLIST, 9999b
.set no_wordlist , 9996b
.set core_wordlist , 9999b
END FORTH_WORDLIST
.endm

.macro STRING string
    .word XT_DOSLITERAL
    .byte .Lstring_end\@ - .Lstring_start\@
.Lstring_start\@:
    .ascii "\string"
.Lstring_end\@:
    .p2align 2,0x0f
.endm

.macro RAMALLOT Name, Length, Padding
    .section amramlo,"aw",%nobits    /* switch to RAM section */
    .set RAM_lower_\Name, .          
    .space \Length
    .set RAM_upper_\Name, .
    .ifnb \Padding
    .space \Padding
    .endif
    .section amforth    /* switch back to flash section */
.endm

.equ Flag_none,    0x00000000

.equ Flag_variable,   0x0001           
.equ Flag_2variable,  0x0002
.equ Flag_colon,      0x0004 
.equ Flag_constant,   0x0008 
.equ Flag_immediate,  0x0010
.equ Flag_value,      0x0020
.equ Flag_defer,      0x0040
.equ Flag_init,       0x0080
.equ Flag_table,      0x0100
.equ Flag_pvalue,     0x0200
.equ Flag_child,      0x0400
.equ Flag_alias,      0x0800
.equ Flag_user,       0x1000

/*
  Note that ideally we would use the XT_\Label symbol as the function symbol, however, thanks to the ARM interworking garbage,
  the assembler will helpfully set the Thumb bit on all the XT_ symbols if we do, assuming they will be eventually jumped to.
  This completely breaks all the ITC code, because all the XT addresses will be off by one and the CPU will likely fault
  quite quickly on unaligned loads.
  So unfortunately we have add another set of symbols for the functions because of ARM, thus the _\Label symbols.
*/
.macro HEADERNOPFA Flags, Name, Label, PFA
    .p2align 2,0x55
VE_\Label:
    .word 9999b /* LFA: Link to FFA of previous word */
    # FFA: Flag field 
9999: .word \Flags
    # NFA: Name field
    # Calculate length of name field
    .byte .Lname_end\@ - .Lname_start\@
    # Insert name string
.Lname_start\@:
    .ascii "\Name"
    # Realign
.Lname_end\@:
    .p2align 2,0xaa
    .global _\Label
    .type _\Label, STT_FUNC
_\Label:
XT_\Label: .word \PFA
.endm

.macro HEADER Flags, Name, Label, PFA
    HEADERNOPFA \Flags, "\Name", \Label, \PFA
PFA_\Label: 
.endm

/*
    Header for words in the no-wordlist.
    Identical to normal header except the wordlist linkage.
*/
.macro NOHEADERNOPFA Flags, Name, Label, PFA
    .p2align 2,0x55
VE_\Label:
    .word 9996b /* LFA: Link to FFA of previous word */
    # FFA: Flag field 
9996: .word \Flags
    # NFA: Name field
    # Calculate length of name field
    .byte .Lname_end\@ - .Lname_start\@
    # Insert name string
.Lname_start\@:
    .ascii "\Name"
    # Realign
.Lname_end\@:
    .p2align 2,0xaa
    .global _\Label
    .type _\Label, STT_FUNC
_\Label:
XT_\Label: .word \PFA
.endm


.macro NOHEADER Flags, Name, Label, PFA
    NOHEADERNOPFA \Flags, "\Name", \Label, \PFA
PFA_\Label: 
.endm

# Use to terminate the function block of a word definition
.macro END Label
    .size _\Label, . - _\Label
.endm

.macro CODEALIAS Name, Label, Target
    HEADER Flag_none, "\Name", \Label, PFA_\Target
.endm

.macro COLONALIAS Name, Label , Target
    HEADER Flag_alias, "\Name", \Label, DOALIAS
    .word PFA_\Target
    .word XT_EXIT
.endm

.macro COLON Name, Label
    HEADER Flag_colon, "\Name", \Label, DOCOLON
.endm

.macro NOCOLON Name, Label
    NOHEADER Flag_colon, "\Name", \Label, DOCOLON
.endm

.macro IMMED Name, Label
    HEADER Flag_immediate, \Name, \Label, DOCOLON
.endm

.macro NOIMMED Name, Label
    NOHEADER Flag_immediate, \Name, \Label, DOCOLON
.endm


.macro VARIABLE Name, Label
    HEADER Flag_variable, "\Name", \Label, PFA_DOVARIABLE
    .section amramlo,"aw",%nobits
    .balign 4
     # Capture current location counter
    .set \Label\()_ram, .          
    .space 4
    .section amforth
    # Write the captured address into flash
    .word \Label\()_ram             
.endm

.macro NOVAR Name, Label
    NOHEADER Flag_variable, "\Name", \Label, PFA_DOVARIABLE
    .section amramlo,"aw",%nobits
    .balign 4
     # Capture current location counter
    .set \Label\()_ram, .          
    .space 4
    .section amforth
    # Write the captured address into flash
    .word \Label\()_ram             
.endm

.macro DVARIABLE Name, Label
    HEADER Flag_variable, "\Name", \Label, PFA_DOVARIABLE
    .section amramlo,"aw",%nobits
    .balign 4
    # Capture current location counter
    .set \Label\()_ram, .           
    .space 8
    .section amforth
    # Write the captured address into flash
    .word \Label\()_ram             
.endm

.macro NODVAR Name, Label
    NOHEADER Flag_variable, "\Name", \Label, PFA_DOVARIABLE
    .section amramlo,"aw",%nobits
    .balign 4
    # Capture current location counter
    .set \Label\()_ram, .           
    .space 8
    .section amforth
    # Write the captured address into flash
    .word \Label\()_ram             
.endm


.macro NVARIABLE Name, Label, N
    HEADER Flag_variable, "\Name", \Label, PFA_DOVARIABLE
    .section amramlo,"aw",%nobits
    .balign 4
    # Capture current location counter
    .set \Label\()_ram, .          
    .space 4*\N
    .section amforth
    # Write the captured address into flash
    .word \Label\()_ram            
.endm

.macro NONVAR Name, Label, N
    NOHEADER Flag_variable, "\Name", \Label, PFA_DOVARIABLE
    .section amramlo,"aw",%nobits
    .balign 4
    # Capture current location counter
    .set \Label\()_ram, .          
    .space 4*\N
    .section amforth
    # Write the captured address into flash
    .word \Label\()_ram            
.endm

.macro USER Name, Label, UOffset
   HEADER Flag_variable, "\Name", \Label, PFA_DOUSER
   .word \UOffset
.endm

# Task-scope user variable at index Index (0 <= Index < USER_VARS).
# Indexes count down from the top of the user area:
# 0 -> slot 31, 1 -> slot 30 ... USER_VARS-1 -> slot USER_UBASE/cellsize.
.macro UVAR Name, Label, Index
   .if (\Index < 0) || (\Index >= USER_VARS)
   .error "UVAR \Name: index \Index out of range"
   .endif
   USER "\Name", \Label, userarea_size - (\Index + 1) * cellsize
.endm

.macro VALUE Name, Label, Default
    HEADER Flag_value|Flag_init, "\Name", \Label, PFA_DOVALUE
   .section amramlo,"aw",%nobits
   .balign 4
    # Capture current location counter
   .set \Label\()_ram, .          
   .space 4
   .section amforth
   # Write the captured address into flash
   .word \Label\()_ram             
   .word \Default
   .word XT_FETCH
   .word XT_STORE
.endm

.macro NOVAL Name, Label, Default
    NOHEADER Flag_value|Flag_init, "\Name", \Label, PFA_DOVALUE
   .section amramlo,"aw",%nobits
   .balign 4
    # Capture current location counter
   .set \Label\()_ram, .          
   .space 4
   .section amforth
   # Write the captured address into flash
   .word \Label\()_ram             
   .word \Default
   .word XT_FETCH
   .word XT_STORE
.endm

.macro PVALUE Name, Label, Default
    HEADER Flag_pvalue|Flag_init, "\Name", \Label, PFA_DOVALUE
   .section amramlo,"aw",%nobits
   .balign 4
    # Capture current location counter
   .set \Label\()_ram, .          
   .space 4
   .section amforth
   # Write the captured address into flash
   .word \Label\()_ram             
   .word \Default
   .word XT_FETCH
   .word XT_PV_STORE
.endm

.macro NOPVAL Name, Label, Default
    NOHEADER Flag_pvalue|Flag_init, "\Name", \Label, PFA_DOVALUE
   .section amramlo,"aw",%nobits
   .balign 4
    # Capture current location counter
   .set \Label\()_ram, .          
   .space 4
   .section amforth
   # Write the captured address into flash
   .word \Label\()_ram             
   .word \Default
   .word XT_FETCH
   .word XT_PV_STORE
.endm

.macro DEFER Name, Label, XT=0
    HEADER Flag_defer|Flag_init, "\Name", \Label, PFA_DODEFER
   .section amramlo,"aw",%nobits
   .balign 4
   # Capture current location counter
   .set _\Label\()_ram, .           
   .space 4
   .section amforth
   # Write the captured address into flash
   .word _\Label\()_ram             
   .word \XT
   .word XT_FETCH
   .word XT_STORE
.endm

# A user defer: its xt is in the running task's user area, at
# USER_<Label> (core/user.inc), so each task has its own. Laid out as
# xdefer: user area offset, default, getter, setter (to calls the
# setter). No Flag_init: (inits) would store through the offset; each
# task's slot gets the default at task set-up (udefer.init,
# core/words/udefer.s).
.macro UDEFER Name, Label, XT
    HEADER Flag_defer, "\Name", \Label, PFA_DOUDEFER
   .word USER_\Label
   .word \XT
   .word XT_UDEFER_FETCH
   .word XT_UDEFER_STORE
.endm

.macro CONSTANT Name, Label, NUM
    HEADER Flag_constant, "\Name", \Label, PFA_DOVARIABLE
    .word \NUM
.endm

.macro NOCON Name, Label, NUM
    NOHEADER Flag_constant, "\Name", \Label, PFA_DOVARIABLE
    .word \NUM
.endm

.macro DATA Name, Label
    HEADER Flag_none, "\Name", \Label, PFA_DODATA
.endm

.macro NODATA Name, Label
    NOHEADER Flag_none, "\Name", \Label, PFA_DODATA
.endm

# ===================
# environment contains colon words only
# ===================

.macro ENV_HEADER Flags, Name, Label, PFA
    .p2align 2,0xf0
VE_ENV_\Label:
    # LFA: Insert Link
    .word 9998b
9998: # FFA: Flag field
    .word \Flags
    # NFA: Name field
    # Calculate length of name field
    .byte .Lname_end\@ - .Lname_start\@
    # Insert name string
.Lname_start\@:
    .ascii "\Name"
    # Realign
.Lname_end\@:
    .p2align 2,0xf0
    .global _\Label
    .type _\Label, STT_FUNC
_\Label:        
XT_ENV_\Label: .word \PFA
PFA_ENV_\Label:
.endm

.macro ENVIRONMENT Name, Label
    ENV_HEADER Flag_none, "\Name", \Label, DOCOLON
.endm

.macro ENV_CONSTANT Name, Label, NUM
    ENV_HEADER Flag_constant, "\Name", \Label, PFA_DOVARIABLE
    .word \NUM
.endm

# ================================
# Arch Wordlist Entry
# different types
# ================================

.macro ARCH_HEADER Flags, Name, Label, PFA
    .p2align 2,0xf0
VE_\Label:
    # LFA: Insert Link
    .word 9997b
9997: # FFA: Flag field
    .word \Flags
    # NFA: Name field
    # Calculate length of name field
    .byte .Lname_end\@ - .Lname_start\@
    # Insert name string
.Lname_start\@:
    .ascii "\Name"
    # Realign
.Lname_end\@:
    .p2align 2,0xf0
    .global _\Label
    .type _\Label, STT_FUNC
_\Label:        
XT_\Label: .word \PFA
PFA_\Label: 
.endm
