#!/usr/bin/env python3
"""End-to-end transpiler test runner for AmForth 32.

Runs plain-text fixture files (`tests/transpiler/cases/*.test`) through
`tools/amforth-shell.py` against a live QEMU target over a local loopback TCP
socket, compares the transpiled ITC assembly against each fixture's expected
output, and optionally verifies that the generated `.s` assembles cleanly with
the target cross-assembler (`--as`).
"""

import argparse
from contextlib import redirect_stdout
from dataclasses import dataclass
import difflib
import fnmatch
import importlib.util
from io import StringIO
import os
import re
import shlex
import signal
import socket
import subprocess
import sys
import tempfile
import time


REPO_ROOT = os.path.dirname(os.path.dirname(os.path.realpath(__file__)))
SHELL_PATH = os.path.join(REPO_ROOT, "tools", "amforth-shell.py")

SECTION_RE = re.compile(r"^=== ([A-Za-z0-9 _-]+) ===$")
PROVENANCE_RE = re.compile(
    r"^# transpiling .+ on \d{4}/\d{2}/\d{2} \d{2}:\d{2}:\d{2}\n\n"
)
DURATION_RE = re.compile(r"^([0-9]+(?:\.[0-9]+)?|\.[0-9]+)([smhd]?)$")
DURATION_UNITS = {"": 1.0, "s": 1.0, "m": 60.0, "h": 3600.0, "d": 86400.0}


def parse_duration(spec: str) -> float:
    match = DURATION_RE.match(spec.strip())
    if not match:
        raise argparse.ArgumentTypeError(f"invalid timeout duration: {spec!r}")
    value = float(match.group(1)) * DURATION_UNITS[match.group(2)]
    if value <= 0:
        raise argparse.ArgumentTypeError(f"timeout must be positive: {spec!r}")
    return value


def load_shell_module():
    spec = importlib.util.spec_from_file_location("amforth_shell", SHELL_PATH)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


@dataclass
class Fixture:
    path: str
    name: str
    description: str
    input_text: str
    expected: str | None
    expect_error: str | None
    no_assemble: bool


def parse_fixture(path: str) -> Fixture:
    """Parse a single-file `.test` transpiler fixture.

    Sections are marked by `=== <Name> ===` lines. At most one blank separator
    line immediately preceding the next section header is trimmed so fixtures
    stay visually readable without altering intentional blank lines inside a
    section.
    """
    with open(path, "r", encoding="utf-8") as f:
        raw = f.read().replace("\r\n", "\n")

    sections: dict[str, list[str]] = {}
    section_order: list[str] = []
    current: str | None = None

    for line in raw.splitlines(keepends=True):
        m = SECTION_RE.match(line.rstrip("\n"))
        if m:
            name = m.group(1).strip()
            if name in sections:
                raise ValueError(f"{path}: duplicate section === {name} ===")
            sections[name] = []
            section_order.append(name)
            current = name
        elif current is not None:
            sections[current].append(line)
        elif line.strip():
            raise ValueError(f"{path}: unexpected text before first section: {line!r}")

    if "Input" not in sections:
        raise ValueError(f"{path}: missing required === Input === section")

    def extract(sec_name: str) -> str:
        text = "".join(sections[sec_name])
        idx = section_order.index(sec_name)
        is_last = idx == len(section_order) - 1
        if not is_last and text.endswith("\n\n"):
            text = text[:-1]
        return text

    description = extract("Description").strip() if "Description" in sections else ""
    input_text = extract("Input")
    expected = extract("Expected") if "Expected" in sections else None
    expect_error = extract("Expect-Error").strip() if "Expect-Error" in sections else None
    no_assemble = "No-Assemble" in sections

    if expected is None and expect_error is None:
        raise ValueError(f"{path}: must define either === Expected === or === Expect-Error ===")
    if expected is not None and expect_error is not None:
        raise ValueError(f"{path}: cannot define both === Expected === and === Expect-Error ===")

    if expected is not None:
        expected = expected.rstrip("\n") + "\n" if expected.strip() else ""

    return Fixture(
        path=path,
        name=os.path.splitext(os.path.basename(path))[0],
        description=description,
        input_text=input_text,
        expected=expected,
        expect_error=expect_error,
        no_assemble=no_assemble,
    )


def write_updated_fixture(fixture: Fixture, new_expected: str) -> None:
    """Rewrite a fixture's === Expected === section in place, preserving Input."""
    parts: list[str] = []
    if fixture.description:
        parts.append(f"=== Description ===\n{fixture.description}\n")
    inp = fixture.input_text
    if inp and not inp.endswith("\n"):
        inp += "\n"
    parts.append(f"=== Input ===\n{inp}")
    if fixture.no_assemble:
        parts.append("=== No-Assemble ===\n")
    exp = new_expected.rstrip("\n") + "\n" if new_expected.strip() else ""
    parts.append(f"=== Expected ===\n{exp}")
    with open(fixture.path, "w", encoding="utf-8") as f:
        f.write("\n".join(parts))


def pick_free_port() -> int:
    with socket.socket(socket.AF_INET, socket.SOCK_STREAM) as s:
        s.bind(("127.0.0.1", 0))
        return s.getsockname()[1]


def terminate_process(proc: subprocess.Popen, grace_seconds: float = 1.0) -> None:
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


class QemuSession:
    """Manages one headless QEMU instance and its connected AMForth shell."""

    def __init__(
        self,
        shell_mod,
        qemu_cmd: list[str],
        sym_file: str,
        timeout: float,
    ):
        self.shell_mod = shell_mod
        self.qemu_cmd = qemu_cmd
        self.sym_file = os.path.abspath(sym_file)
        self.timeout = timeout
        self.proc: subprocess.Popen | None = None
        self.shell = None
        self.progress_log: list[str] = []

    def start(self) -> None:
        self.stop()
        port = pick_free_port()
        cmd = [
            *self.qemu_cmd,
            "-display",
            "none",
            "-chardev",
            f"socket,id=amforth,host=127.0.0.1,port={port},server=on,wait=on",
            "-serial",
            "chardev:amforth",
        ]
        self.proc = subprocess.Popen(
            cmd,
            stdin=subprocess.DEVNULL,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.PIPE,
            start_new_session=True,
        )

        # Wait until QEMU accepts a connection on the socket.
        deadline = time.monotonic() + min(self.timeout, 10.0)
        connected = False
        last_err: Exception | None = None
        while time.monotonic() < deadline:
            if self.proc.poll() is not None:
                err_out = self.proc.stderr.read().decode("utf-8", errors="replace")
                raise RuntimeError(
                    f"QEMU exited early (rc={self.proc.returncode}): {err_out.strip()}"
                )
            try:
                with redirect_stdout(StringIO()):
                    shell = self.shell_mod.AMForth(serial_port=f"socket://127.0.0.1:{port}")
                shell.progress_callback = self._record_progress
                shell._config.current_behavior.error_on_output = False
                shell._config.current_behavior.timeout = self.timeout
                shell._sym_file = self.sym_file
                shell.serial_connect()
                self.shell = shell
                connected = True
                break
            except Exception as exc:
                last_err = exc
                time.sleep(0.025)

        if not connected:
            self.stop()
            raise RuntimeError(f"Timed out connecting to QEMU socket on port {port}: {last_err}")

        self.shell.find_prompt()
        self.shell._load_symbols()
        if not self.shell._xt_addresses:
            raise RuntimeError(f"No XT symbols loaded from {self.sym_file}")
        self.shell._update_cpu()

    def _record_progress(self, kind, lineno, info) -> None:
        if lineno:
            self.progress_log.append(f"|{kind[:1]}|{lineno:5d}|{info}")
        else:
            self.progress_log.append(f"|{kind[:1]}={info}")

    def clear_log(self) -> None:
        self.progress_log.clear()

    def reset_ram(self) -> bool:
        """Reset RAM dictionary and verify transpiler state is clean."""
        if self.shell is None or self.proc is None or self.proc.poll() is not None:
            return False
        try:
            self.shell.send_line("empty.ram")
            resp = self.shell.read_response()
            if not resp.endswith(" ok"):
                return False
            self.shell.send_line("tpile @ .")
            resp = self.shell.read_response()
            return resp.strip() in ("0 ok", "0  ok")
        except Exception:
            return False

    def stop(self) -> None:
        if self.shell is not None:
            try:
                self.shell.serial_disconnect()
            except Exception:
                pass
            self.shell = None
        if self.proc is not None:
            terminate_process(self.proc)
            if self.proc.stderr is not None:
                try:
                    self.proc.stderr.close()
                except OSError:
                    pass
            self.proc = None


def build_as_flags(asflags_str: str, includes_str: str) -> list[str]:
    """Filter target ASFLAGS/INCLUDES for standalone GAS syntax verification."""
    flags: list[str] = ["--warn", "--fatal-warnings"]
    for tok in shlex.split(asflags_str):
        if tok.startswith("-a") or tok == "-g":
            continue
        if tok in ("--warn", "--fatal-warnings"):
            continue
        flags.append(tok)
    flags.extend(["-I", "."])
    flags.extend(shlex.split(includes_str))
    return flags


def assemble_check(
    as_bin: str,
    as_flags: list[str],
    transpiled_body: str,
    work_dir: str,
    case_name: str,
) -> tuple[bool, str]:
    """Assemble transpiled ITC output using the target cross-assembler."""
    as_base = os.path.basename(as_bin)
    if "arm" in as_base:
        arch_preamble = (
            ".syntax unified\n"
            ".cpu cortex-m4\n"
            ".thumb\n"
            '.include "config.inc"\n'
            '.include "build-config.inc"\n'
            '.include "arm/macros.inc"\n'
        )
    elif "riscv" in as_base:
        arch_preamble = (
            ".option norvc\n"
            ".option norelax\n"
            '.include "config.inc"\n'
            '.include "build-config.inc"\n'
            '.include "rv/macros.inc"\n'
        )
    else:
        return False, f"Unrecognized cross-assembler architecture: {as_bin}"

    body_path = os.path.join(work_dir, f"{case_name}.out.s")
    harness_path = os.path.join(work_dir, f"{case_name}.harness.s")
    with open(body_path, "w", encoding="latin1") as f:
        f.write(transpiled_body)

    harness = (
        arch_preamble
        + '.include "user.inc"\n'
        + '.include "tests/transpiler/asm_stubs.inc"\n'
        + '.section amforth, "ax"\n'
        + "STARTDICT\n"
        + f'.include "{body_path}"\n'
    )
    with open(harness_path, "w", encoding="latin1") as f:
        f.write(harness)

    proc = subprocess.run(
        [as_bin, *as_flags, "-o", "/dev/null", harness_path],
        capture_output=True,
        text=True,
    )
    if proc.returncode != 0:
        msg = (proc.stderr or proc.stdout).strip()
        return False, f"GAS assembly failed (rc={proc.returncode}):\n{msg}"
    return True, ""


def format_diff(expected: str, actual: str, case_name: str) -> str:
    exp_lines = expected.splitlines(keepends=True)
    act_lines = actual.splitlines(keepends=True)
    diff = list(
        difflib.unified_diff(
            exp_lines,
            act_lines,
            fromfile=f"{case_name} (expected)",
            tofile=f"{case_name} (actual)",
        )
    )
    out = "".join(diff)
    if not out and expected != actual:
        out = f"Whitespace/newline difference:\n  expected={expected!r}\n  actual  ={actual!r}\n"
    elif expected.rstrip() == actual.rstrip() and expected != actual:
        out += "\n(Hint: difference is in trailing whitespace)\n"
    return out


def discover_fixtures(cases_dir: str, patterns: list[str]) -> list[Fixture]:
    if not os.path.isdir(cases_dir):
        raise FileNotFoundError(f"Cases directory not found: {cases_dir}")
    paths = sorted(
        os.path.join(cases_dir, fn)
        for fn in os.listdir(cases_dir)
        if fn.endswith(".test")
    )
    fixtures = [parse_fixture(p) for p in paths]
    if patterns:
        filtered = []
        for fx in fixtures:
            if any(
                fnmatch.fnmatch(fx.name, pat)
                or fnmatch.fnmatch(os.path.basename(fx.path), pat)
                or pat in fx.name
                for pat in patterns
            ):
                filtered.append(fx)
        fixtures = filtered
    return fixtures


def main() -> int:
    parser = argparse.ArgumentParser(
        description="Run end-to-end AmForth 32 transpiler fixture tests under QEMU."
    )
    parser.add_argument("--sym-file", required=True, help="Path to target build/amforth.sym")
    parser.add_argument(
        "--cases-dir",
        default=os.path.join(REPO_ROOT, "tests", "transpiler", "cases"),
        help="Directory containing .test fixtures",
    )
    parser.add_argument(
        "--case",
        action="append",
        default=[],
        help="Filter fixtures by name, substring, or glob (repeatable)",
    )
    parser.add_argument(
        "--timeout",
        default="15s",
        help="Per-operation serial/startup timeout (default: 15s)",
    )
    parser.add_argument(
        "--isolate",
        action="store_true",
        help="Start a fresh QEMU process for every fixture instead of reusing one",
    )
    parser.add_argument(
        "--update",
        action="store_true",
        help="Rewrite === Expected === sections with actual transpiler output",
    )
    parser.add_argument(
        "--verbose",
        "-v",
        action="store_true",
        help="Print fixture descriptions and shell progress logs",
    )
    parser.add_argument("--as", dest="as_bin", default=None, help="Cross-assembler binary for GAS check")
    parser.add_argument("--asflags", default="", help="Target ASFLAGS for GAS check")
    parser.add_argument("--includes", default="", help="Target INCLUDES for GAS check")
    parser.add_argument("qemu_cmd", nargs="+", help="QEMU command and arguments (after --)")
    args = parser.parse_args()

    timeout_secs = parse_duration(args.timeout)
    shell_mod = load_shell_module()
    AMForthException = shell_mod.AMForthException

    fixtures = discover_fixtures(args.cases_dir, args.case)
    if not fixtures:
        print("ERROR: no matching transpiler test fixtures found", file=sys.stderr)
        return 1

    as_flags = build_as_flags(args.asflags, args.includes) if args.as_bin else []

    def handle_signal(signum, _frame):
        raise SystemExit(128 + signum)

    prev_sigint = signal.signal(signal.SIGINT, handle_signal)
    prev_sigterm = signal.signal(signal.SIGTERM, handle_signal)

    session = QemuSession(shell_mod, args.qemu_cmd, args.sym_file, timeout_secs)
    start = time.monotonic()
    pass_count = 0
    fail_count = 0
    updated_count = 0

    try:
        with tempfile.TemporaryDirectory(prefix="amforth-tpile-") as work_dir:
            if not args.isolate:
                session.start()

            for fx in fixtures:
                if args.isolate or session.shell is None:
                    session.start()

                session.clear_log()
                src_path = os.path.join(work_dir, f"{fx.name}.f")
                with open(src_path, "w", encoding="latin1") as f:
                    f.write(fx.input_text)

                needs_restart = False
                case_ok = False
                was_updated = False
                detail = ""

                try:
                    # Capture noisy upload_file stdout ("**** ...") so runner output stays clean
                    with redirect_stdout(StringIO()):
                        raw_out = session.shell.transpile_source(src_path)
                except AMForthException as exc:
                    if fx.expect_error is not None:
                        if re.search(fx.expect_error, str(exc)):
                            case_ok = True
                        else:
                            detail = (
                                f"Error message mismatch:\n"
                                f"  expected regex: {fx.expect_error!r}\n"
                                f"  actual error  : {str(exc)!r}"
                            )
                    else:
                        detail = f"Unexpected AMForthException: {exc}"
                    # After an error, reset RAM and verify tpile- ran; restart if dirty
                    if not session.reset_ram():
                        needs_restart = True
                except Exception as exc:
                    detail = f"Unexpected {type(exc).__name__}: {exc}"
                    needs_restart = True
                else:
                    if fx.expect_error is not None:
                        detail = (
                            f"Expected error matching {fx.expect_error!r}, "
                            f"but transpilation succeeded"
                        )
                    else:
                        m = PROVENANCE_RE.match(raw_out)
                        if not m:
                            detail = f"Missing or malformed provenance header:\n{raw_out[:200]!r}"
                        else:
                            body = raw_out[m.end():].replace("\r\n", "\n")
                            body_norm = body.rstrip("\n") + "\n" if body.strip() else ""
                            if args.update:
                                if body_norm != fx.expected:
                                    write_updated_fixture(fx, body_norm)
                                    updated_count += 1
                                    was_updated = True
                                case_ok = True
                            elif body_norm == fx.expected:
                                case_ok = True
                            else:
                                detail = format_diff(fx.expected or "", body_norm, fx.name)

                            if case_ok and args.as_bin and not fx.no_assemble:
                                asm_ok, asm_msg = assemble_check(
                                    args.as_bin, as_flags, body_norm, work_dir, fx.name
                                )
                                if not asm_ok:
                                    case_ok = False
                                    detail = asm_msg

                    if not args.isolate and not session.reset_ram():
                        needs_restart = True

                if args.isolate or needs_restart:
                    session.stop()

                if case_ok:
                    pass_count += 1
                    tag = "UPDATE" if was_updated else "PASS"
                    suffix = f"  ({fx.description})" if args.verbose and fx.description else ""
                    print(f"{tag:6s} {fx.name}{suffix}", flush=True)
                else:
                    fail_count += 1
                    print(f"FAIL   {fx.name}", flush=True)
                    if detail:
                        print(detail.rstrip(), flush=True)
                    if args.verbose and session.progress_log:
                        print("--- shell progress ---", flush=True)
                        print("\n".join(session.progress_log), flush=True)
    finally:
        session.stop()
        signal.signal(signal.SIGINT, prev_sigint)
        signal.signal(signal.SIGTERM, prev_sigterm)

    elapsed = time.monotonic() - start
    extra = f", UPDATED: {updated_count}" if args.update else ""
    asm_note = " (with GAS check)" if args.as_bin else ""
    print(
        f"TRANSPILER TESTS{asm_note}: PASS: {pass_count}, FAIL: {fail_count}"
        f"{extra}, TIME: {elapsed:.2f}s",
        flush=True,
    )
    return 0 if fail_count == 0 and pass_count > 0 else 1


if __name__ == "__main__":
    sys.exit(main())
