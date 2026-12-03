#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-only
#
# Run examples/blinkenlights.frt on the RISC-V QEMU target with a working
# operator prompt.
#
# QEMU serves the AmForth serial port on a local TCP socket and nc is the
# terminal. (Piping into "make stdio" does not work interactively: QEMU
# makes the terminal non-blocking and the cat reading the keyboard dies.)
#
# Usage:  examples/blinkenlights.sh            (port 4445)
#         PORT=4500 examples/blinkenlights.sh
# Needs:  rv/mcu/qemu built (make all), qemu-system-riscv32, nc, lsof.
# Quit:   Ctrl-C. The terminal is restored and QEMU stopped.
#
# Port 4444 is avoided on purpose: it is OpenOCD's default telnet port.

set -u

PORT=${PORT:-4445}
QEMU_RV32=${QEMU_RV32:-qemu-system-riscv32}

here=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$here/.." && pwd)
elf=$root/rv/mcu/qemu/build/amforth.elf
demo=$here/blinkenlights.frt

die() { echo "blinkenlights.sh: $*" >&2; exit 1; }

[ -f "$elf" ]  || die "no $elf (run make all in rv/mcu/qemu)"
[ -f "$demo" ] || die "no $demo"
for tool in "$QEMU_RV32" nc lsof; do
    command -v "$tool" >/dev/null || die "$tool not found"
done

# Refuse a port someone else is already listening on.
if lsof -nP -t -iTCP:"$PORT" -sTCP:LISTEN >/dev/null 2>&1; then
    die "port $PORT is in use: $(lsof -nP -iTCP:"$PORT" -sTCP:LISTEN | tail -n +2)"
fi

log=$(mktemp -t blinkenlights-qemu.XXXXXX)
qpid=
tty_saved=

cleanup() {
    [ -n "$tty_saved" ] && stty "$tty_saved" 2>/dev/null
    [ -n "$qpid" ] && kill "$qpid" 2>/dev/null && wait "$qpid" 2>/dev/null
    printf '\033[r\033[0m\n'     # reset scroll region and colours
    rm -f "$log"
}
trap cleanup EXIT
trap 'exit 130' INT TERM

# Start QEMU detached from the terminal; wait=on holds the CPU until nc
# connects, so no output is lost.
"$QEMU_RV32" -M virt -bios none \
    -device loader,file="$elf",cpu-num=0 \
    -display none \
    -chardev socket,id=sock0,host=127.0.0.1,port="$PORT",server=on,wait=on \
    -serial chardev:sock0 </dev/null >"$log" 2>&1 &
qpid=$!

# Connect only once QEMU itself is the listener on the port.
for _ in $(seq 50); do
    kill -0 "$qpid" 2>/dev/null || die "QEMU exited: $(cat "$log")"
    [ "$(lsof -nP -t -iTCP:"$PORT" -sTCP:LISTEN 2>/dev/null)" = "$qpid" ] && break
    sleep 0.1
done
[ "$(lsof -nP -t -iTCP:"$PORT" -sTCP:LISTEN 2>/dev/null)" = "$qpid" ] \
    || die "QEMU is not listening on port $PORT: $(cat "$log")"

# Keys go to AmForth one at a time, unechoed (AmForth echoes them).
# Ctrl-C still works.
if [ -t 0 ]; then
    tty_saved=$(stty -g)
    stty -echo -icanon
fi

# Load the demo, then hand the keyboard to the operator prompt.
{ cat "$demo"; cat; } | nc 127.0.0.1 "$PORT"
