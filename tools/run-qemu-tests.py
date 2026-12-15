#!/usr/bin/env python3
"""
Run AmForth tests under QEMU (or another stdio target), stopping as soon as
Forth prints the completion sentinel while keeping a hard timeout for hangs.

QEMU targets have no uniform guest-initiated shutdown, so stopping them with
a fixed `timeout` forces every passing run to wait the full timeout window.
This runner replaces the `cat | timeout | tee | results.awk` pipeline so
passing runs finish immediately and failures/timeouts still leave a complete
log and summary.

Process management
------------------
1. Session isolation: The child is started with `start_new_session=True`,
   making it the leader of its own process group (`pgid == proc.pid`). This
   lets teardown signal QEMU and any helper children together via `os.killpg`
   without risking signals to `make` or the user's shell, and prevents a
   terminal Ctrl-C from racing with our cleanup.
2. Deadlock-free stdio multiplexing: Preprocessed test suites (~50 KB) exceed
   typical OS pipe buffers, and AmForth echoes/executes while reading input.
   Both `stdin` and `stdout` are put in non-blocking mode and driven together
   in one `selectors` loop with raw `os.read`/`os.write` calls. This avoids
   pipe deadlocks and prevents stdio block buffering from hiding the sentinel.
   `stderr` is left inherited so emulator diagnostics stay visible to the user
   without polluting the Forth output log.
3. Termination conditions: The loop exits as soon as any of three things
   occurs: (a) the finish sentinel line is observed on `stdout`, (b) `stdout`
   hits EOF because the target exited on its own (e.g. the ARM Linux target
   after `stdin` closes), or (c) the monotonic timeout deadline expires.
4. Guaranteed cleanup: `SIGINT` and `SIGTERM` are converted to `SystemExit`
   so user interrupts follow the exact same `finally` teardown as normal
   completion and timeouts. Pipes are closed before signaling so a full pipe
   cannot stall exit; teardown then sends `SIGTERM` to the child process group
   for a clean shutdown and escalates to `SIGKILL` after a short grace window
   so no orphaned QEMU process survives.
"""

import argparse
import os
import re
import selectors
import signal
import subprocess
import sys
import time


DURATION_RE = re.compile(r"^([0-9]+(?:\.[0-9]+)?|\.[0-9]+)([smhd]?)$")
DURATION_UNITS = {"": 1.0, "s": 1.0, "m": 60.0, "h": 3600.0, "d": 86400.0}


def parse_duration(spec: str) -> float:
    """Accept GNU `timeout` duration syntax (e.g. 10s, 2m, 3.5) so existing
    Makefile and CI TIMEOUT values work without requiring GNU coreutils."""
    match = DURATION_RE.match(spec.strip())
    if not match:
        raise argparse.ArgumentTypeError(f"invalid timeout duration: {spec!r}")
    value = float(match.group(1)) * DURATION_UNITS[match.group(2)]
    if value <= 0:
        raise argparse.ArgumentTypeError(f"timeout must be positive: {spec!r}")
    return value


class ResultsTracker:
    """Inline equivalent of tests/results.awk so test progress streams live
    and the runner directly controls early termination and exit status."""

    RE_INPUT_TEST = re.compile(r"^T\{.*\}T")
    RE_TEST = re.compile(r"^> T\{.*\}T")
    RE_FAIL = re.compile(r" \?\? |INCORRECT RESULT|WRONG NUMBER")

    def __init__(
        self,
        finish_re: re.Pattern,
        input_path: str = "",
        input_tests: list[tuple[int, str]] | None = None,
    ):
        self.finish_re = finish_re
        self.input_path = input_path
        self.input_tests = input_tests or []
        self.next_input_idx = 0
        self.pass_count = 0
        self.fail_count = 0
        self.unknown_count = 0
        self.finished = False
        # Holds the most recent echoed `T{ ... }T` line (and its 1-based input
        # line number) until its result arrives, so failures report both.
        self.marker = ""
        self.marker_lineno: int | None = None

    def _match_input_lineno(self, test_text: str) -> int | None:
        """Advance sequentially through indexed input tests so duplicate test
        lines resolve to the occurrence that just executed."""
        for idx in range(self.next_input_idx, len(self.input_tests)):
            lineno, expected = self.input_tests[idx]
            if expected == test_text:
                self.next_input_idx = idx + 1
                return lineno
        return None

    def feed_line(self, line: str) -> bool:
        """Update counts from one decoded output line; return True once the
        finish sentinel has been seen so the caller can stop the target."""
        if self.finish_re.search(line):
            self.finished = True
        if line.startswith("> TESTING "):
            print(line, flush=True)
        if self.RE_TEST.search(line):
            self.marker = line
            self.marker_lineno = self._match_input_lineno(line[2:])
            return self.finished
        # AmForth emits a blank line between the echoed input and its response;
        # ignore it so `marker` stays paired with the actual outcome line.
        if not line.strip():
            return self.finished
        if self.marker:
            if self.RE_FAIL.search(line):
                self.fail_count += 1
                if self.marker_lineno is not None:
                    prefix = (
                        f"{self.input_path}:{self.marker_lineno}: "
                        if self.input_path
                        else f"{self.marker_lineno}: "
                    )
                    print(f"{prefix}{self.marker}", flush=True)
                else:
                    print(self.marker, flush=True)
                print(line, flush=True)
            elif " ok" in line:
                self.pass_count += 1
            else:
                self.unknown_count += 1
            self.marker = ""
            self.marker_lineno = None
        return self.finished

    def print_summary(self, elapsed_secs: float) -> None:
        print(
            f"FINISHED: {'Y' if self.finished else 'N'}, "
            f"PASS: {self.pass_count}, FAIL: {self.fail_count}, "
            f"UNKNOWN: {self.unknown_count}, TIME: {elapsed_secs:.2f}s",
            flush=True,
        )

    @property
    def ok(self) -> bool:
        return self.finished and self.fail_count == 0 and self.unknown_count == 0


def index_input_tests(input_data: memoryview) -> list[tuple[int, str]]:
    """Map `T{ ... }T` lines in the input file to their 1-based line numbers,
    normalizing control characters the same way AmForth's `accept` echoes them."""
    text = bytes(input_data).decode("utf-8", errors="replace")
    indexed = []
    for lineno, raw in enumerate(text.split("\n"), 1):
        line = raw.rstrip("\r")
        if ResultsTracker.RE_INPUT_TEST.search(line):
            # AmForth's `accept` echoes control chars (< 32, e.g. TAB) as spaces.
            echoed = "".join(" " if ord(ch) < 32 else ch for ch in line)
            indexed.append((lineno, echoed))
    return indexed


def terminate_process(proc: subprocess.Popen, grace_seconds: float = 1.0) -> None:
    """Ensure the child's entire process group is stopped and reaped.

    Tries SIGTERM first so QEMU can tear down cleanly, then falls back to
    SIGKILL if it refuses to exit within `grace_seconds`.
    """
    if proc.poll() is not None:
        return
    try:
        os.killpg(proc.pid, signal.SIGTERM)
    except ProcessLookupError:
        return
    try:
        proc.wait(timeout=grace_seconds)
    except subprocess.TimeoutExpired:
        try:
            os.killpg(proc.pid, signal.SIGKILL)
        except ProcessLookupError:
            return
        proc.wait()


def run_tests(
    command: list[str],
    input_path: str,
    log_path: str,
    timeout_secs: float,
    timeout_label: str,
    finish_re: re.Pattern,
) -> int:
    # Buffer the whole test script up front so the selector loop never blocks
    # on disk reads and partial writes can slice without copying.
    with open(input_path, "rb") as f:
        input_data = memoryview(f.read())

    tracker = ResultsTracker(
        finish_re,
        input_path=input_path,
        input_tests=index_input_tests(input_data),
    )
    timed_out = False

    # Route interrupts through SystemExit so the `finally` block always tears
    # down QEMU while preserving conventional 128+signum exit codes.
    def handle_signal(signum, _frame):
        raise SystemExit(128 + signum)

    prev_sigint = signal.signal(signal.SIGINT, handle_signal)
    prev_sigterm = signal.signal(signal.SIGTERM, handle_signal)

    # Use a monotonic clock so wall-clock adjustments cannot skew the timeout
    # or reported elapsed time.
    start = time.monotonic()
    deadline = start + timeout_secs

    try:
        # `stderr` is intentionally inherited so QEMU warnings/errors reach the
        # terminal instead of corrupting the Forth log or result parser.
        proc = subprocess.Popen(
            command,
            stdin=subprocess.PIPE,
            stdout=subprocess.PIPE,
            start_new_session=True,
        )
    except OSError as exc:
        signal.signal(signal.SIGINT, prev_sigint)
        signal.signal(signal.SIGTERM, prev_sigterm)
        print(f"ERROR: failed to start {command[0]!r}: {exc}", file=sys.stderr)
        return 127

    assert proc.stdin is not None
    assert proc.stdout is not None
    stdin_fd = proc.stdin.fileno()
    stdout_fd = proc.stdout.fileno()
    # Non-blocking raw fds bypass Python's stdio buffering, which would
    # otherwise prefetch bytes invisible to `selectors` or block mid-transfer.
    os.set_blocking(stdin_fd, False)
    os.set_blocking(stdout_fd, False)

    sel = selectors.DefaultSelector()
    sel.register(stdout_fd, selectors.EVENT_READ, data="stdout")
    in_pos = 0
    stdin_open = True
    if len(input_data) > 0:
        sel.register(stdin_fd, selectors.EVENT_WRITE, data="stdin")
    else:
        proc.stdin.close()
        stdin_open = False

    def close_stdin() -> None:
        """Close the child's stdin once input is exhausted (or the pipe breaks)
        so targets that exit on EOF, such as arm/mcu/linux, can terminate."""
        nonlocal stdin_open
        if stdin_open:
            try:
                sel.unregister(stdin_fd)
            except KeyError:
                pass
            try:
                proc.stdin.close()
            except OSError:
                pass
            stdin_open = False

    line_buf = bytearray()

    try:
        with open(log_path, "wb") as log_file:
            while True:
                remaining = deadline - time.monotonic()
                if remaining <= 0:
                    timed_out = True
                    break

                events = sel.select(timeout=remaining)
                if not events:
                    timed_out = True
                    break

                stop = False
                for key, _ in events:
                    if key.data == "stdin":
                        try:
                            written = os.write(
                                stdin_fd, input_data[in_pos : in_pos + 4096]
                            )
                            in_pos += written
                            if in_pos >= len(input_data):
                                close_stdin()
                        except BlockingIOError:
                            pass
                        except (BrokenPipeError, OSError):
                            # The child may have exited or crashed early; stop
                            # writing but keep draining stdout for diagnostics.
                            close_stdin()
                    else:
                        try:
                            chunk = os.read(stdout_fd, 4096)
                        except BlockingIOError:
                            continue
                        if not chunk:
                            stop = True
                            break
                        # Flush immediately so a timeout or crash still leaves
                        # all output seen up to the hang in build/tests.log.
                        log_file.write(chunk)
                        log_file.flush()
                        line_buf.extend(chunk)
                        while True:
                            nl = line_buf.find(b"\n")
                            if nl == -1:
                                break
                            raw_line = bytes(line_buf[:nl])
                            del line_buf[: nl + 1]
                            line = raw_line.decode("utf-8", errors="replace").rstrip(
                                "\r"
                            )
                            if tracker.feed_line(line):
                                stop = True
                                break
                        if stop:
                            break
                if stop:
                    break
    except SystemExit:
        raise
    finally:
        # Close our pipe endpoints before terminating so the child cannot hang
        # waiting on pipe I/O during shutdown.
        close_stdin()
        try:
            sel.unregister(stdout_fd)
        except KeyError:
            pass
        sel.close()
        try:
            proc.stdout.close()
        except OSError:
            pass
        terminate_process(proc)
        signal.signal(signal.SIGINT, prev_sigint)
        signal.signal(signal.SIGTERM, prev_sigterm)

    # Flush a final line that lacked a trailing newline (e.g. on EOF/timeout)
    # unless we already stopped on the finish sentinel.
    if line_buf and not tracker.finished:
        tail = bytes(line_buf).decode("utf-8", errors="replace").rstrip("\r")
        tracker.feed_line(tail)

    if timed_out:
        print(
            f"ERROR: test run timed out after {timeout_label}",
            file=sys.stderr,
            flush=True,
        )

    elapsed = time.monotonic() - start
    tracker.print_summary(elapsed)
    return 0 if tracker.ok and not timed_out else 1


def main() -> int:
    parser = argparse.ArgumentParser(
        description="Run AmForth tests under QEMU, stopping when TESTS FINISHED is observed."
    )
    parser.add_argument(
        "--timeout",
        required=True,
        help="Maximum duration to allow the test run (e.g. 10s, 3s, 2m, 5).",
    )
    parser.add_argument(
        "--input",
        required=True,
        help="Path to Forth test input file to send to stdin.",
    )
    parser.add_argument(
        "--log",
        required=True,
        help="Path to write raw test output log.",
    )
    parser.add_argument(
        "--finish-pattern",
        default=r"^TESTS FINISHED$",
        # Anchored to match Forth's executed output rather than the echoed
        # `> s" TESTS FINISHED" type cr` line, catching stuck compile/comment state.
        help="Regex matching the output line that signals completion (default: ^TESTS FINISHED$).",
    )
    parser.add_argument(
        "command",
        nargs="+",
        help="Target command and arguments to run (pass after --).",
    )
    args = parser.parse_args()
    timeout_secs = parse_duration(args.timeout)
    finish_re = re.compile(args.finish_pattern)

    return run_tests(
        command=args.command,
        input_path=args.input,
        log_path=args.log,
        timeout_secs=timeout_secs,
        timeout_label=args.timeout,
        finish_re=finish_re,
    )


if __name__ == "__main__":
    sys.exit(main())
