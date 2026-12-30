#!/usr/bin/env python3
"""End-to-end debugger test runner for AmForth 32.

Runs plain-text interactive transcript fixtures (`tests/debugger/cases/*.test`)
through `tools/amforth-shell.py` against a live QEMU target (over a local
loopback TCP socket by default, or `--stdio`), normalizes target-dependent
addresses and base interpreter stack frames, and compares the resulting
transcript line-by-line against each fixture's `=== Session ===` section.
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
import select
import signal
import socket
import subprocess
import sys
import time


REPO_ROOT = os.path.dirname(os.path.dirname(os.path.realpath(__file__)))
SHELL_PATH = os.path.join(REPO_ROOT, "tools", "amforth-shell.py")

SECTION_RE = re.compile(r"^=== ([A-Za-z0-9 _-]+) ===$")
DURATION_RE = re.compile(r"^([0-9]+(?:\.[0-9]+)?|\.[0-9]+)([smhd]?)$")
DURATION_UNITS = {"": 1.0, "s": 1.0, "m": 60.0, "h": 3600.0, "d": 86400.0}

DS_RE = re.compile(r"^DS\((\d+)\):(.*)$")
RS_RE = re.compile(r"^RS\((\d+)\):(.*)$")
ITC_RE = re.compile(r"^([0-9A-F]{8}) ([0-9A-F]{8})(?:\s+(.*))?$")
BT_RE = re.compile(r"^(BT: \[T\d+ -?\d+\]).*$")
NONAME_FRAME_RE = re.compile(r"^[0-9A-F]{8}(\+\d+)$")

RS_BASE_PREFIXES = ("rword.interpret+", "interpret+", "quit+")
BRANCH_XTS = frozenset({
    "XT_DOBRANCH",
    "XT_DOCONDBRANCH",
    "XT_DOLOOP",
    "XT_DOPLUSLOOP",
})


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


class PipeSerial:
    """Minimal serial-like wrapper around a QEMU `-serial stdio` process."""

    def __init__(self, proc: subprocess.Popen, timeout: float):
        self._proc = proc
        self.timeout = timeout

    def write(self, data: bytes) -> int:
        assert self._proc.stdin is not None
        return self._proc.stdin.write(data)

    def flush(self) -> None:
        assert self._proc.stdin is not None
        self._proc.stdin.flush()

    def read(self, n: int = 1) -> bytes:
        assert self._proc.stdout is not None
        fd = self._proc.stdout.fileno()
        ready, _, _ = select.select([fd], [], [], self.timeout)
        if not ready:
            return b""
        return os.read(fd, n)

    def close(self) -> None:
        pass


@dataclass
class Fixture:
    path: str
    name: str
    description: str
    commands: list[str]
    session_text: str


def parse_fixture(path: str) -> Fixture:
    """Parse a `.test` debugger transcript fixture.

    Lines in `=== Session ===` beginning with `> ` (normal prompt) or `# `
    (debugger prompt) are input commands sent to the target; all other lines
    are expected normalized output lines.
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

    if "Session" not in sections:
        raise ValueError(f"{path}: missing required === Session === section")

    def extract(sec_name: str) -> str:
        text = "".join(sections[sec_name])
        idx = section_order.index(sec_name)
        is_last = idx == len(section_order) - 1
        if not is_last and text.endswith("\n\n"):
            text = text[:-1]
        return text

    description = extract("Description").strip() if "Description" in sections else ""
    session_raw = extract("Session")
    session_text = session_raw.rstrip("\n") + "\n" if session_raw.strip() else ""

    commands: list[str] = []
    for line in session_text.splitlines():
        if line.startswith("> ") or line.startswith("# "):
            commands.append(line[2:])
    if not commands:
        raise ValueError(f"{path}: === Session === contains no '> ' or '# ' input lines")

    return Fixture(
        path=path,
        name=os.path.splitext(os.path.basename(path))[0],
        description=description,
        commands=commands,
        session_text=session_text,
    )


def write_updated_fixture(fixture: Fixture, new_session: str) -> None:
    """Rewrite a fixture's === Session === section in place."""
    parts: list[str] = []
    if fixture.description:
        parts.append(f"=== Description ===\n{fixture.description}\n")
    sess = new_session.rstrip("\n") + "\n" if new_session.strip() else ""
    parts.append(f"=== Session ===\n{sess}")
    with open(fixture.path, "w", encoding="utf-8") as f:
        f.write("\n".join(parts))


class TranscriptNormalizer:
    """Normalize volatile target fields in interactive debugger responses.

    Keeps prompt transitions (`>` vs `#`), data-stack depth and values,
    user-word return-stack frames with relative depth (`RS(+delta)`), and
    word names / `<<(IP)<<` markers from ITC dumps, while stripping raw hex
    addresses, VM caller frames below `rword.interpret`, trailing RAM cells
    past `XT_EXIT`, and raw backtrace addresses in `BT:` error lines.
    """

    def __init__(self, shell, ram_dict_range: tuple[int, int] | None = None):
        self.shell = shell
        self.ram_dict_range = ram_dict_range
        self.base_rs_depth: int | None = None

    def _normalize_ds_token(self, tok: str) -> str:
        if self.ram_dict_range is not None:
            try:
                val = int(tok, 10) & 0xFFFFFFFF
            except ValueError:
                return tok
            lo, hi = self.ram_dict_range
            if lo <= val < hi:
                return "<ram-addr>"
        return tok

    def normalize_response(self, raw: str) -> list[str]:
        lines = raw.splitlines()
        if len(lines) >= 2 and DS_RE.match(lines[0]) and RS_RE.match(lines[1]):
            return self._normalize_debug_frame(lines)
        out: list[str] = []
        for line in lines:
            stripped = line.strip()
            if not stripped:
                continue
            m_bt = BT_RE.match(stripped)
            if m_bt:
                out.append(f"{m_bt.group(1)} ...")
                continue
            m_itc = ITC_RE.match(stripped)
            if m_itc:
                rest = (m_itc.group(3) or "").strip()
                out.append(
                    re.sub(r"\s+<<\(IP\)<<", " <<(IP)<<", rest)
                    if rest
                    else m_itc.group(2)
                )
                continue
            out.append(re.sub(r"\s+", " ", stripped))
        return out

    def _normalize_debug_frame(self, lines: list[str]) -> list[str]:
        out: list[str] = []

        # Line 0: DS(N): items...
        m_ds = DS_RE.match(lines[0])
        assert m_ds is not None
        ds_items = " ".join(self._normalize_ds_token(t) for t in m_ds.group(2).split())
        out.append(f"DS({m_ds.group(1)}): {ds_items}" if ds_items else f"DS({m_ds.group(1)}):")

        # Line 1: RS(N): frames...
        m_rs = RS_RE.match(lines[1])
        assert m_rs is not None
        rs_depth = int(m_rs.group(1))
        if self.base_rs_depth is None:
            self.base_rs_depth = rs_depth
        delta = rs_depth - self.base_rs_depth
        sign = f"+{delta}" if delta >= 0 else str(delta)
        frames = m_rs.group(2).split()
        kept: list[str] = []
        truncated = False
        for frame in frames:
            if any(frame.startswith(pfx) for pfx in RS_BASE_PREFIXES):
                truncated = True
                break
            m_noname = NONAME_FRAME_RE.match(frame)
            kept.append(f"<noname>{m_noname.group(1)}" if m_noname else frame)
        if truncated:
            kept.append("...")
        out.append(f"RS({sign}): {' '.join(kept)}" if kept else f"RS({sign}):")

        # Lines 2+: ITC cells
        prev_was_branch = False
        for line in lines[2:]:
            m_itc = ITC_RE.match(line.strip())
            if not m_itc:
                stripped = line.strip()
                if stripped:
                    out.append(stripped)
                prev_was_branch = False
                continue
            xt_hex = m_itc.group(2)
            rest = (m_itc.group(3) or "").strip()
            xt_sym = self.shell._translate_address(xt_hex)

            if prev_was_branch:
                marker = " <<(IP)<<" if "<<(IP)<<" in rest else ""
                out.append(f"<addr>{marker}")
                prev_was_branch = False
                continue

            if rest:
                norm_rest = re.sub(r"\s+<<\(IP\)<<", " <<(IP)<<", rest)
                out.append(norm_rest)
            else:
                out.append(xt_hex)

            if xt_sym == "XT_EXIT":
                break
            prev_was_branch = xt_sym in BRANCH_XTS

        return out


class DebugSession:
    """Manages one headless QEMU instance and interactive AMForth shell."""

    def __init__(
        self,
        shell_mod,
        qemu_cmd: list[str],
        sym_file: str,
        timeout: float,
        use_stdio: bool = False,
    ):
        self.shell_mod = shell_mod
        self.qemu_cmd = qemu_cmd
        self.sym_file = os.path.abspath(sym_file)
        self.timeout = timeout
        self.use_stdio = use_stdio
        self.proc: subprocess.Popen | None = None
        self.shell = None
        self.ram_dict_range: tuple[int, int] | None = None
        self.raw_log: list[str] = []

    def start(self) -> None:
        self.stop()
        if self.use_stdio:
            cmd = [*self.qemu_cmd, "-display", "none", "-serial", "stdio"]
            self.proc = subprocess.Popen(
                cmd,
                stdin=subprocess.PIPE,
                stdout=subprocess.PIPE,
                stderr=subprocess.PIPE,
                bufsize=0,
                start_new_session=True,
            )
            with redirect_stdout(StringIO()):
                shell = self.shell_mod.AMForth()
            shell.progress_callback = lambda *_args: None
            shell._config.current_behavior.error_on_output = False
            shell._config.current_behavior.timeout = self.timeout
            shell._sym_file = self.sym_file
            shell._serialconn = PipeSerial(self.proc, self.timeout)
            self.shell = shell
        else:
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
                        shell = self.shell_mod.AMForth(
                            serial_port=f"socket://127.0.0.1:{port}"
                        )
                    shell.progress_callback = lambda *_args: None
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
                raise RuntimeError(
                    f"Timed out connecting to QEMU socket on port {port}: {last_err}"
                )

        self.shell.find_prompt()
        self.shell._load_symbols()
        if not self.shell._xt_addresses:
            raise RuntimeError(f"No XT symbols loaded from {self.sym_file}")
        self.shell.send_line("dp0.ram u. dp.ram.max u.")
        bounds = self.shell.read_response_interactive()
        if bounds.endswith(" ok"):
            parts = bounds[:-3].strip().split()
            if len(parts) == 2:
                self.ram_dict_range = (int(parts[0], 10), int(parts[1], 10))

    def clear_log(self) -> None:
        self.raw_log.clear()

    def run_fixture(self, fx: Fixture) -> str:
        assert self.shell is not None
        norm = TranscriptNormalizer(self.shell, self.ram_dict_range)
        out_lines: list[str] = []
        for cmd in fx.commands:
            prompt = "#" if self.shell._in_debugger else ">"
            out_lines.append(f"{prompt} {cmd}")
            self.shell.send_line(cmd)
            resp = self.shell.read_response_interactive()
            self.raw_log.append(
                f"{prompt} {cmd}\n[in_debugger={self.shell._in_debugger}]\n{resp}"
            )
            out_lines.extend(f"\t{ln}" for ln in norm.normalize_response(resp))
        return "\n".join(out_lines) + "\n"

    def reset(self) -> bool:
        """Reset RAM dictionary, clear data stack, and disable debugger."""
        if self.shell is None or self.proc is None or self.proc.poll() is not None:
            return False
        try:
            self.shell.send_line("-debug 0 debug.next ! sp0 sp! empty.ram")
            resp = self.shell.read_response_interactive()
            if self.shell._in_debugger or not resp.endswith(" ok"):
                return False
            self.shell.send_line("debug.break @ . depth .")
            resp = self.shell.read_response_interactive()
            return (not self.shell._in_debugger) and resp[:-3].strip().split() == ["0", "0"]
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
            for stream in (self.proc.stdin, self.proc.stdout):
                if stream is not None:
                    try:
                        stream.close()
                    except OSError:
                        pass
            terminate_process(self.proc)
            if self.proc.stderr is not None:
                try:
                    self.proc.stderr.close()
                except OSError:
                    pass
            self.proc = None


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
        fixtures = [
            fx for fx in fixtures
            if any(
                fnmatch.fnmatch(fx.name, pat)
                or fnmatch.fnmatch(os.path.basename(fx.path), pat)
                or pat in fx.name
                for pat in patterns
            )
        ]
    return fixtures


def main() -> int:
    parser = argparse.ArgumentParser(
        description="Run end-to-end AmForth 32 debugger transcript fixtures under QEMU."
    )
    parser.add_argument(
        "--sym-file", required=True, help="Path to target build/amforth.sym"
    )
    parser.add_argument(
        "--cases-dir",
        default=os.path.join(REPO_ROOT, "tests", "debugger", "cases"),
        help="Directory containing .test debugger fixtures",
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
        help="Rewrite === Session === sections with actual normalized output",
    )
    parser.add_argument(
        "--stdio",
        action="store_true",
        help="Connect to QEMU over -serial stdio instead of a local TCP socket",
    )
    parser.add_argument(
        "--verbose",
        "-v",
        action="store_true",
        help="Print fixture descriptions and raw transcripts on failure",
    )
    parser.add_argument("qemu_cmd", nargs="+", help="QEMU command and arguments (after --)")
    args = parser.parse_args()

    timeout_secs = parse_duration(args.timeout)
    shell_mod = load_shell_module()

    fixtures = discover_fixtures(args.cases_dir, args.case)
    if not fixtures:
        print("ERROR: no matching debugger test fixtures found", file=sys.stderr)
        return 1

    def handle_signal(signum, _frame):
        raise SystemExit(128 + signum)

    prev_sigint = signal.signal(signal.SIGINT, handle_signal)
    prev_sigterm = signal.signal(signal.SIGTERM, handle_signal)

    session = DebugSession(
        shell_mod, args.qemu_cmd, args.sym_file, timeout_secs, use_stdio=args.stdio
    )
    start = time.monotonic()
    pass_count = 0
    fail_count = 0
    updated_count = 0

    try:
        if not args.isolate:
            session.start()

        for fx in fixtures:
            if args.isolate or session.shell is None:
                session.start()

            session.clear_log()
            needs_restart = False
            case_ok = False
            was_updated = False
            detail = ""

            try:
                actual = session.run_fixture(fx)
            except Exception as exc:
                detail = f"{type(exc).__name__}: {exc}"
                needs_restart = True
            else:
                if args.update:
                    if actual != fx.session_text:
                        write_updated_fixture(fx, actual)
                        updated_count += 1
                        was_updated = True
                    case_ok = True
                elif actual == fx.session_text:
                    case_ok = True
                else:
                    detail = format_diff(fx.session_text, actual, fx.name)

            if not args.isolate and not needs_restart and not session.reset():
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
                if args.verbose and session.raw_log:
                    print("--- raw debugger transcript ---", flush=True)
                    print("\n".join(session.raw_log), flush=True)
    finally:
        session.stop()
        signal.signal(signal.SIGINT, prev_sigint)
        signal.signal(signal.SIGTERM, prev_sigterm)

    elapsed = time.monotonic() - start
    extra = f", UPDATED: {updated_count}" if args.update else ""
    print(
        f"DEBUGGER TESTS: PASS: {pass_count}, FAIL: {fail_count}{extra}, TIME: {elapsed:.2f}s",
        flush=True,
    )
    return 0 if fail_count == 0 and pass_count > 0 else 1


if __name__ == "__main__":
    sys.exit(main())
