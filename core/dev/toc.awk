# Scavenge the list of files in build/amforth.dep and
# spit out the headers of all the words encountered.
# Along the way attach the file:line location to each.

# skip macros.inc files
FILENAME == "core/macros.inc" { nextfile }
FILENAME == "arm/macros.inc" { nextfile }
FILENAME == "rv/macros.inc" { nextfile }
# match($0, /COLON[[:space:]]+".*",/) { print substr($0, RSTART + 7, RLENGTH - 9) }
/CODEWORD[[:space:]]+".*"/ { $1=$1; print $0 " @ " FILENAME ":" FNR }
/CODEALIAS[[:space:]]+".*"/ { $1=$1; print $0 " @ " FILENAME ":" FNR }
/NOCODE[[:space:]]+".*"/ { $1=$1; print $0 " @ " FILENAME ":" FNR }
/COLON[[:space:]]+".*"/ { $1=$1; print $0 " @ " FILENAME ":" FNR }
/COLONALIAS[[:space:]]+".*"/ { $1=$1; print $0 " @ " FILENAME ":" FNR }
/IMMEDALIAS[[:space:]]+".*"/ { $1=$1; print $0 " @ " FILENAME ":" FNR }
/NOCOLON[[:space:]]+".*"/ { $1=$1; print $0 " @ " FILENAME ":" FNR }
/IMMED[[:space:]]+".*"/ { $1=$1; print $0 " @ " FILENAME ":" FNR }
/NOIMMED[[:space:]]+".*"/ { $1=$1; print $0 " @ " FILENAME ":" FNR }
/VARIABLE[[:space:]]+".*"/ { $1=$1; print $0 " @ " FILENAME ":" FNR }
/NOVAR[[:space:]]+".*"/ { $1=$1; print $0 " @ " FILENAME ":" FNR }
/DVARIABLE[[:space:]]+".*"/ { $1=$1; print $0 " @ " FILENAME ":" FNR }
/NODVAR[[:space:]]+".*"/ { $1=$1; print $0 " @ " FILENAME ":" FNR }
/NVARIABLE[[:space:]]+".*"/ { $1=$1; print $0 " @ " FILENAME ":" FNR }
/NONVAR[[:space:]]+".*"/ { $1=$1; print $0 " @ " FILENAME ":" FNR }
/USER[[:space:]]+".*"/ { $1=$1; print $0 " @ " FILENAME ":" FNR }
/UVAR[[:space:]]+".*"/ { $1=$1; print $0 " @ " FILENAME ":" FNR }
/VALUE[[:space:]]+".*"/ { $1=$1; print $0 " @ " FILENAME ":" FNR }
/NOVAL[[:space:]]+".*"/ { $1=$1; print $0 " @ " FILENAME ":" FNR }
/PVALUE[[:space:]]+".*"/ { $1=$1; print $0 " @ " FILENAME ":" FNR }
/NOPVAL[[:space:]]+".*"/ { $1=$1; print $0 " @ " FILENAME ":" FNR }
/DEFER[[:space:]]+".*"/ { $1=$1; print $0 " @ " FILENAME ":" FNR }
/UDEFER[[:space:]]+".*"/ { $1=$1; print $0 " @ " FILENAME ":" FNR }
/CONSTANT[[:space:]]+".*"/ { $1=$1; print $0 " @ " FILENAME ":" FNR }
/NOCON[[:space:]]+".*"/ { $1=$1; print $0 " @ " FILENAME ":" FNR }
/DATA[[:space:]]+".*"/ { $1=$1; print $0 " @ " FILENAME ":" FNR }
/NODATA[[:space:]]+".*"/ { $1=$1; print $0 " @ " FILENAME ":" FNR }
/ENVIRONMENT[[:space:]]+".*"/ { $1=$1; print $0 " @ " FILENAME ":" FNR }
/ENV_CONSTANT[[:space:]]+".*"/ { $1=$1; print $0 " @ " FILENAME ":" FNR }
# RISC-V
/CSR[[:space:]]+".*"/ { $1=$1; print $0 " @ " FILENAME ":" FNR }
# ARM
/ARM_COLON[[:space:]]+".*"/ { $1=$1; print $0 " @ " FILENAME ":" FNR }
/ARM_CONSTANT[[:space:]]+".*"/ { $1=$1; print $0 " @ " FILENAME ":" FNR }
