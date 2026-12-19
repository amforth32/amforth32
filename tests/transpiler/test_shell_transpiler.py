#!/usr/bin/env python3
"""Host-side unit tests for the transpiler logic in tools/amforth-shell.py.

Runs without QEMU or a cross-toolchain:
    python3 -m unittest discover -s tests/transpiler -v
"""

import importlib.util
from io import StringIO
from contextlib import redirect_stdout
import os
import re
import tempfile
import unittest
import unittest.mock


REPO_ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.realpath(__file__))))
SHELL_PATH = os.path.join(REPO_ROOT, "tools", "amforth-shell.py")


def _load_shell_module():
    spec = importlib.util.spec_from_file_location("amforth_shell", SHELL_PATH)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


amforth_shell = _load_shell_module()
AMForth = amforth_shell.AMForth
AMForthException = amforth_shell.AMForthException
nameToSymbol = amforth_shell.nameToSymbol


PROVENANCE_RE = re.compile(
    r"^# transpiling .+ on \d{4}/\d{2}/\d{2} \d{2}:\d{2}:\d{2}\n\n"
)


def make_shell(xt_map=None, ram_areas=None, var_map=None):
    """Build an AMForth instance populated with a deterministic in-memory symbol table."""
    with redirect_stdout(StringIO()):
        shell = AMForth()
    shell.progress_callback = lambda *_args: None
    xt_map = xt_map or {
        0x00001000: "XT_DOCOLON",
        0x00001010: "XT_DOLITERAL",
        0x00001020: "XT_DOSLITERAL",
        0x00001030: "XT_EXECUTE",
        0x00001040: "XT_DUP",
        0x00001050: "XT_PLUS",
        0x00001060: "XT_DOCONDBRANCH",
        0x00001070: "XT_DOBRANCH",
        0x00001080: "XT_EXIT",
        0x00001090: "PFA_DOVARIABLE",
        0x000010A0: "PFA_DOVALUE",
        0x000010B0: "PFA_DODEFER",
        0x000010C0: "PFA_DOUSER",
        0x000010D0: "PFA_DODATA",
    }
    for addr in sorted(xt_map):
        shell._xt_addresses.append(addr)
        shell._xt_symbols.append(xt_map[addr])
    if ram_areas:
        for addr in sorted(ram_areas):
            shell._ram_area_addrs.append(addr)
            shell._ram_area_symbols.append(ram_areas[addr])
    if var_map:
        for addr in sorted(var_map):
            shell._var_addrs.append(addr)
            shell._var_symbols.append(var_map[addr])
    return shell


def run_process_lines(shell, lines, filename=None):
    filename = filename or os.path.join(REPO_ROOT, "tests", "transpiler", "dummy.f")
    buf = StringIO()
    with redirect_stdout(buf):
        shell.process_transpiled_lines(lines, filename)
    raw = buf.getvalue()
    match = PROVENANCE_RE.match(raw)
    assert match is not None, f"Missing provenance header in:\n{raw}"
    return raw[match.end():]


class TestNameToSymbol(unittest.TestCase):
    def test_plain_and_leading_digit(self):
        self.assertEqual(nameToSymbol("dup"), "DUP")
        self.assertEqual(nameToSymbol("0="), "N0EQ")
        self.assertEqual(nameToSymbol("1+"), "N1PLUS")
        self.assertEqual(nameToSymbol("2drop"), "N2DROP")

    def test_punctuation_mappings(self):
        self.assertEqual(nameToSymbol("foo.bar?"), "FOODOTBARQ")
        self.assertEqual(nameToSymbol("a->b"), "AMINUS2B")
        self.assertEqual(nameToSymbol("[char]"), "LBRACKCHARRBRACK")
        self.assertEqual(nameToSymbol("s\""), "SQUO")
        self.assertEqual(nameToSymbol("c!@"), "CBANGAT")
        self.assertEqual(nameToSymbol(":~"), "COLONTILDE")

    def test_unmapped_character_returns_none(self):
        self.assertIsNone(nameToSymbol("bad\u00e9name"))


class TestTranslateAddress(unittest.TestCase):
    def test_xt_ram_stack_and_var(self):
        shell = make_shell(
            ram_areas={
                0x20000000: "RAM_DICT",
                0x20001000: "RAM_rstack",
                0x20001400: "RAM_END",
            },
            var_map={
                0x20002000: "foo_ram",
                0x20002004: "bar_ram",
            },
        )
        self.assertEqual(shell._translate_address("00001040"), "XT_DUP")
        self.assertEqual(shell._translate_address("00001040+4"), "XT_DUP+4")
        self.assertEqual(shell._translate_address("20000000"), "RAM_DICT")
        self.assertEqual(shell._translate_address("20000010"), "RAM_DICT+16")
        self.assertEqual(shell._translate_address("200013F0"), "RAM_END-16")
        self.assertEqual(shell._translate_address("20002000+0"), "foo_ram+0")
        self.assertIsNone(shell._translate_address("30000000"))
        self.assertIsNone(shell._translate_address("nothex"))


class TestCollapseAdjacentLabels(unittest.TestCase):
    def test_collapses_chain_and_rewrites_refs(self):
        lines = [
            (": demo", "WW64656D6F X20000100 X00001000", []),
            ("    if if dup then then", "X00001060 F20000110 X00001060 F20000118 X00001040 L20000118 L20000110", []),
            ("    ;", "X00001080 END", []),
        ]
        collapsed = AMForth._collapse_adjacent_labels(lines)
        self.assertEqual(
            collapsed[1][1],
            "X00001060 F20000118 X00001060 F20000118 X00001040 L20000118",
        )

    def test_collapses_across_lines_and_resets_per_word(self):
        lines = [
            (": w1", "WW7731 X20000100 X00001000", []),
            ("    begin", "L20000110", []),
            ("    begin dup until until ;", "L20000114 X00001040 X00001060 B20000114 X00001060 B20000110 X00001080 END", []),
            (": w2", "WW7732 X20000200 X00001000", []),
            ("    if dup then ;", "X00001060 F20000114 X00001040 L20000114 X00001080 END", []),
        ]
        collapsed = AMForth._collapse_adjacent_labels(lines)
        # In w1, L20000114 aliases to L20000110
        self.assertEqual(collapsed[1][1], "L20000110")
        self.assertEqual(
            collapsed[2][1],
            "X00001040 X00001060 B20000110 X00001060 B20000110 X00001080 END",
        )
        # In w2, L20000114 is fresh and untouched
        self.assertEqual(
            collapsed[4][1],
            "X00001060 F20000114 X00001040 L20000114 X00001080 END",
        )


class TestProcessTranspiledLines(unittest.TestCase):
    def test_folding_and_directives(self):
        shell = make_shell()
        lines = [
            (": demo", "WW64656D6F X20000100 X00001000", []),
            ('    s" hi" s" " symbol XT_FOO execute', "X00001020 S6869 X00001020 S X00001010 ^XT_FOO X00001030 X00000000", []),
            ("    ;", "X00001080 END", []),
        ]
        out = run_process_lines(shell, lines)
        self.assertIn('COLON "demo", DEMO\n', out)
        self.assertIn('    STRING "hi"\n', out)
        self.assertIn('    STRING ""\n', out)
        self.assertIn("    .word XT_FOO\n", out)
        self.assertNotIn("XT_DOSLITERAL", out)
        self.assertNotIn("XT_EXECUTE", out)
        self.assertIn("END DEMO\n", out)

    def test_data_word_byte_switching(self):
        shell = make_shell()
        lines = [
            ("create tbl", "WD74626C X20000100 X000010D0", []),
            ("    $12 , $34 c, symbol S_B c, symbol S_W ,", "#12 $34 `S_B ^S_W", []),
            ("    tpile.end", "END", []),
        ]
        out = run_process_lines(shell, lines)
        self.assertIn('DATA "tbl", TBL\n', out)
        self.assertIn("    .word 0x12\n    .byte 0x34, S_B\n    .word S_W\n", out)
        self.assertIn("END TBL\n", out)

    def test_defer_default_xt_and_label_before_passthrough(self):
        shell = make_shell()
        lines = [
            ("defer mydef", "WF6D79646566 X20000100 X000010B0 END", []),
            (": lblpt", "WW6C626C7074 X20000120 X00001000", []),
            ("    if dup then", "X00001060 F20000130 X00001040 L20000130", []),
            (None, ".endif\n", None),
            ("    ;", "X00001080 END", []),
        ]
        out = run_process_lines(shell, lines)
        self.assertIn('DEFER "mydef", MYDEF, 0\nEND MYDEF\n', out)
        self.assertIn("1:\n.endif\n", out)
        # No emitted line should carry trailing whitespace
        for lineno, l in enumerate(out.splitlines(), 1):
            self.assertEqual(l, l.rstrip(), f"line {lineno} has trailing whitespace: {l!r}")

    def test_xdefer_default(self):
        shell = make_shell()
        lines = [
            ("' dup xdefer xa", "WF7861 X20000100 X000010B0 X00001040 END", []),
            ("symbol XT_LATER xdefer xb", "WF7862 X20000120 X000010B0 ^XT_LATER END", []),
            (": xw ;", "WW7877 X20000140 X00001000 X00001080 END", []),
            ("' xw xdefer xc", "WF7863 X20000160 X000010B0 X20000140 END", []),
            ("0 xdefer xd", "WF7864 X20000180 X000010B0 X00000000 END", []),
        ]
        out = run_process_lines(shell, lines)
        self.assertIn('DEFER "xa", XA, XT_DUP\nEND XA\n', out)
        self.assertIn('DEFER "xb", XB, XT_LATER\nEND XB\n', out)
        self.assertIn('DEFER "xc", XC, XT_XW\nEND XC\n', out)
        self.assertIn('DEFER "xd", XD, 0\nEND XD\n', out)

    def test_xdefer_default_unknown_word(self):
        shell = make_shell()
        lines = [
            ("' foo xdefer xe", "WF7865 X20000100 X000010B0 X00009990 END", []),
        ]
        with self.assertRaises(AMForthException) as cm:
            run_process_lines(shell, lines)
        self.assertIn('DEFER "xe": default 00009990 is not a known word', str(cm.exception))

    def test_variable_and_nvariable(self):
        shell = make_shell()
        lines = [
            ("variable v1", "WV7631 X20000100 X00001090 END", []),
            ("16 nvariable nv1", "WV6E7631 X20000120 X00001090 #10 END", []),
            ("symbol BUF_LEN nvariable nv2", "WV6E7632 X20000140 X00001090 ^BUF_LEN END", []),
        ]
        out = run_process_lines(shell, lines)
        self.assertIn('VARIABLE "v1", V1\nEND V1\n', out)
        self.assertIn('NVARIABLE "nv1", NV1, 16\nEND NV1\n', out)
        self.assertIn('NVARIABLE "nv2", NV2, BUF_LEN\nEND NV2\n', out)

    def test_signature_only_word_comments(self):
        shell = make_shell()
        lines = [
            (": multi ( a -- b )", "WW6D756C7469 X20000100 X00001000", []),
            ("    dup ;", "X00001040 X00001080 END", []),
            (": single ( a -- b ) dup ;", "WW73696E676C65 X20000120 X00001000 X00001040 X00001080 END", []),
            (": dual ( a -- b )(C: -- ) dup ;", "WW6475616C X20000140 X00001000 X00001040 X00001080 END", []),
        ]
        out = run_process_lines(shell, lines)
        self.assertIn('COLON "multi", MULTI /* ( a -- b ) */\n', out)
        self.assertIn('COLON "single", SINGLE /* ( a -- b ) */\n', out)
        self.assertIn('COLON "dual", DUAL /* ( a -- b )(C: -- ) */\n', out)

    def test_symbol_table_isolation_and_sorted_insert(self):
        shell = make_shell()
        # Use an address BELOW the base flash XT table to verify sorted bisect insertion
        lines1 = [
            (": low", "WW6C6F77 X00000500 X00001000", []),
            ("    low ;", "X00000500 X00001080 END", []),
        ]
        out1 = run_process_lines(shell, lines1)
        self.assertIn(".word XT_LOW, XT_EXIT", out1)
        # Ensure XT_LOW did not leak into the shell's base symbol table
        self.assertNotIn("XT_LOW", shell._xt_symbols)
        self.assertNotIn(0x00000500, shell._xt_addresses)

    def test_unrecognized_word_type_raises(self):
        shell = make_shell()
        lines = [("weird foo", "W?666F6F X20000100 X00001000", [])]
        with self.assertRaises(AMForthException):
            run_process_lines(shell, lines)

    def test_invalid_symbol_char_raises(self):
        shell = make_shell()
        bad_hex = "a\u00e9".encode("latin1").hex().upper()
        lines = [(": a\u00e9 ;", f"WW{bad_hex} X20000100 X00001000 X00001080 END", [])]
        with self.assertRaises(AMForthException):
            run_process_lines(shell, lines)


class EchoSerial:
    """A serial port that echoes every character written to it."""
    def __init__(self):
        self.pending = []
    def write(self, data):
        self.pending.extend(data.decode())
    def flush(self):
        pass
    def read(self, _n):
        return self.pending.pop(0).encode() if self.pending else b""


class TestSessionNames(unittest.TestCase):
    """Words transpiled earlier in a session are named in later files."""
    def _define_low(self, shell):
        lines = [
            (": low", "WW6C6F77 X00000500 X00001000", []),
            ("    ;", "X00001080 END", []),
        ]
        run_process_lines(shell, lines)

    def test_word_from_an_earlier_file_is_named(self):
        shell = make_shell()
        self._define_low(shell)
        lines = [
            (": high", "WW68696768 X00000600 X00001000", []),
            ("    low ;", "X00000500 X00001080 END", []),
        ]
        out = run_process_lines(shell, lines)
        self.assertIn(".word XT_LOW, XT_EXIT", out)
        # the base table still holds the symbol file only
        self.assertNotIn("XT_LOW", shell._xt_symbols)
        self.assertNotIn("XT_HIGH", shell._xt_symbols)
        self.assertEqual(shell._tp_session, {0x500: "XT_LOW", 0x600: "XT_HIGH"})

    def test_empty_ram_forgets_the_session(self):
        shell = make_shell()
        self._define_low(shell)
        shell._serialconn = EchoSerial()
        shell.send_line("1 2 +")
        self.assertEqual(shell._tp_session, {0x500: "XT_LOW"})
        shell.send_line("empty.ram")
        self.assertEqual(shell._tp_session, {})
        lines = [
            (": high", "WW68696768 X00000600 X00001000", []),
            ("    low ;", "X00000500 X00001080 END", []),
        ]
        out = run_process_lines(shell, lines)
        self.assertNotIn("XT_LOW", out)


class TestPassthroughAndComments(unittest.TestCase):
    def _run_send(self, source_text):
        shell = make_shell()
        shell._transpiling = True
        shell._transpiled_lines = []
        shell._config.push_file("<test>")
        shell._config.current_behavior.error_on_output = False
        shell._serialconn = type("FakeSerial", (), {"timeout": 1.0})()
        sent = []
        shell.send_line = lambda line: sent.append(line)
        shell.read_response = lambda: " ok"
        shell._send_file_contents(StringIO(source_text))
        shell._config.pop_file()
        return sent, shell._transpiled_lines

    def test_passthrough_variants_and_comment_escape(self):
        src = (
            "{ .if FOO == 1 }\n"
            "  {{ \n"
            "    .word 1\n"
            "  }}\n"
            "\\ comment with { brace } ignored\n"
            "dup { .nop }\n"
        )
        sent, captured = self._run_send(src)
        self.assertEqual(sent, ["dup"])
        passthroughs = [resp for (line, resp, _c) in captured if line is None]
        self.assertIn(".if FOO == 1\n", passthroughs)
        self.assertTrue(any(".word 1\n" in p for p in passthroughs))
        self.assertIn(".nop\n", passthroughs)

    def test_unclosed_passthrough_raises(self):
        with self.assertRaises(AMForthException):
            self._run_send("{\n  .word 1\n")


class TestProvenanceAndTargetUpdate(unittest.TestCase):
    def test_source_from_target_validation(self):
        shell = make_shell()
        with tempfile.TemporaryDirectory() as tmp:
            shell._amforth_root = tmp
            src_dir = os.path.join(tmp, "core", "src")
            words_dir = os.path.join(tmp, "core", "words")
            os.makedirs(src_dir)
            os.makedirs(words_dir)
            src_file = os.path.join(src_dir, "demo.f")
            with open(src_file, "w") as f:
                f.write(": demo ;\n")

            good_target = os.path.join(words_dir, "demo.s")
            with open(good_target, "w") as f:
                f.write("# transpiling core/src/demo.f on 2026/12/14 10:00:00\n")
            self.assertEqual(shell._source_from_target(good_target), os.path.abspath(src_file))

            # Missing header
            no_hdr = os.path.join(words_dir, "nohdr.s")
            with open(no_hdr, "w") as f:
                f.write("COLON \"x\", X\n")
            with self.assertRaises(AMForthException):
                shell._source_from_target(no_hdr)

            # Absolute path rejected
            abs_hdr = os.path.join(words_dir, "abshdr.s")
            with open(abs_hdr, "w") as f:
                f.write(f"# transpiling {src_file} on 2026/12/14 10:00:00\n")
            with self.assertRaises(AMForthException):
                shell._source_from_target(abs_hdr)

            # Missing referenced source rejected
            missing_hdr = os.path.join(words_dir, "missing.s")
            with open(missing_hdr, "w") as f:
                f.write("# transpiling core/src/nope.f on 2026/12/14 10:00:00\n")
            with self.assertRaises(AMForthException):
                shell._source_from_target(missing_hdr)

    def test_transpile_file_rewrites_target_in_place(self):
        shell = make_shell()
        with tempfile.TemporaryDirectory() as tmp:
            shell._amforth_root = tmp
            src_dir = os.path.join(tmp, "core", "src")
            words_dir = os.path.join(tmp, "core", "words")
            os.makedirs(src_dir)
            os.makedirs(words_dir)
            src_file = os.path.join(src_dir, "demo.f")
            with open(src_file, "w") as f:
                f.write(": demo ;\n")
            target_file = os.path.join(words_dir, "demo.s")
            with open(target_file, "w") as f:
                f.write("# transpiling core/src/demo.f on 2026/12/14 10:00:00\nold\n")

            shell._filedirs = {"demo.f": [src_dir]}
            shell._word_files = {"demo.s": [target_file]}
            shell.transpile_source = lambda sp, display_name=None: (
                "# transpiling core/src/demo.f on 2026/12/14 12:00:00\n\nNEW OUTPUT\n"
            )
            shell.transpile_file(target_file)
            with open(target_file) as f:
                content = f.read()
            self.assertIn("NEW OUTPUT\n", content)

            with self.assertRaises(AMForthException):
                shell.transpile_file(os.path.join(tmp, "bad.txt"))

    def test_transpile_file_to_writes_output_only(self):
        shell = make_shell()
        output = "# transpiling core/src/demo.f on 2026/12/14 12:00:00\n\nNEW OUTPUT\n"
        with tempfile.TemporaryDirectory() as tmp:
            shell._amforth_root = tmp
            src_dir = os.path.join(tmp, "core", "src")
            words_dir = os.path.join(tmp, "core", "words")
            os.makedirs(src_dir)
            os.makedirs(words_dir)
            src_file = os.path.join(src_dir, "demo.f")
            with open(src_file, "w") as f:
                f.write(": demo ;\n")
            target_file = os.path.join(words_dir, "demo.s")
            old_target = "# transpiling core/src/demo.f on 2026/12/14 10:00:00\nold\n"
            with open(target_file, "w") as f:
                f.write(old_target)
            shell._filedirs = {"demo.f": [src_dir]}
            shell._word_files = {"demo.s": [target_file]}
            shell.transpile_source = lambda sp, display_name=None: output

            # A source with --to: the file holds the output alone, stdout stays empty.
            out_file = os.path.join(tmp, "out", "demo-other.s")
            os.makedirs(os.path.dirname(out_file))
            buf = StringIO()
            with redirect_stdout(buf):
                shell.transpile_file(src_file, out_file)
            self.assertEqual(buf.getvalue(), "")
            with open(out_file) as f:
                self.assertEqual(f.read(), output)

            # A target .s with --to: written to the new file, the .s left as it was.
            out2 = os.path.join(tmp, "out", "demo-target.s")
            shell.transpile_file(target_file, out2)
            with open(out2) as f:
                self.assertEqual(f.read(), output)
            with open(target_file) as f:
                self.assertEqual(f.read(), old_target)

    def test_to_option_pairs_and_limits(self):
        shell = make_shell()
        argv = ["amforth-shell.py", "--transpile", "a.frt", "--to", "a.s",
                "--transpile", "b.frt"]
        with unittest.mock.patch("sys.argv", argv):
            shell.parse_arg()
        self.assertEqual(shell._transpile_files, ["a.frt", "b.frt"])
        self.assertEqual(shell._transpile_to, [os.path.abspath("a.s")])

        argv = ["amforth-shell.py", "--transpile", "a.frt", "--to", "a.s", "--to", "b.s"]
        with unittest.mock.patch("sys.argv", argv), \
                unittest.mock.patch("sys.stderr", StringIO()):
            with self.assertRaises(SystemExit):
                shell.parse_arg()


# While transpiling, the shell takes { ... } anywhere before a line's first \
# as pass-through: removed from the line, not sent to the target. A brace
# meant as Forth text (in a string, a ( ) comment or after char) is lost
# without a warning (common/snag.md 60: lib/fs-fat.frt fat.ok-c?).
BRACE_OPENER_RE = re.compile(r'(?:^|(?<=\s))(?:(\S*")|(\()|(\[char\]|char))(?=\s)', re.I)
BRACE_SOURCE_DIRS = ("lib", "core/src", "arm/src", "rv/src", "examples")
BRACE_SOURCE_EXTS = (".f", ".frt", ".fs", ".fth")
# Known cases, as (repo path, line text): each must still be there, so a fix
# shows up here too. Remove an entry when its line is fixed.
BRACE_KNOWN = {
    # snag 60: core/words/fs-fat.s carries the fix as a hand edit
    ("lib/fs-fat.frt", "  >r s\" !#$%&'()-@^_`{}~\" 2dup r> cscan nip swap < nip ;"),
    ("lib/fs-fat-pretty.frt", "   s\" !#$%&'()-@^_`{}~\" fat.one-of?"),
}


def brace_protected_spans(code):
    """Spans of code that are Forth text: string bodies, ( ) comments, char words."""
    spans, pos = [], 0
    while True:
        m = BRACE_OPENER_RE.search(code, pos)
        if not m:
            return spans
        start = m.end() + 1
        if m.group(1) or m.group(2):
            end = code.find('"' if m.group(1) else ")", start)
            end = len(code) if end < 0 else end
            spans.append((start, end))
            pos = end + 1
        else:
            word = re.match(r"\s*(\S+)", code[m.end():])
            if not word:
                return spans
            first = m.end() + word.start(1)
            spans.append((first, first + len(word.group(1))))
            pos = first + len(word.group(1))


def brace_eaten(line):
    """True if the shell would take a brace in line that Forth needs."""
    cut = line.find("\\")
    code = line if cut < 0 else line[:cut]
    return any(re.search(r"[{}]", code[a:b]) for a, b in brace_protected_spans(code))


class TestBracesEatenByPassthrough(unittest.TestCase):
    def test_shell_drops_braces_inside_a_string(self):
        # The mechanism: a string loses its braces on the way to the target.
        sent, _captured = TestPassthroughAndComments._run_send(
            None, 's" x{}y" type\n')
        self.assertEqual(sent, ['s" xy" type'])

    def test_brace_eaten_detector(self):
        for line in ('s" a{b}c" type', '  ." {" cr', 'abort" no }"',
                     '[char] { emit', 'char } emit', ': w ( {a} -- ) ;'):
            self.assertTrue(brace_eaten(line), line)
        for line in ('{ .if WANT_THROWTXT == YES }', '{ .endif }', '{{', '}}',
                     'dup { .p2align 2 } 1+ ;', '\\ a { comment }',
                     'dup \\ s" {" in a comment', 's" no braces" type'):
            self.assertFalse(brace_eaten(line), line)

    def test_no_new_braces_lost_in_sources(self):
        # Test files (T{ ... }T) are never transpiled and are skipped.
        found = set()
        for top in BRACE_SOURCE_DIRS:
            for root, _dirs, files in os.walk(os.path.join(REPO_ROOT, top)):
                for name in files:
                    if not name.endswith(BRACE_SOURCE_EXTS):
                        continue
                    path = os.path.join(root, name)
                    with open(path, encoding="latin1") as f:
                        text = f.read()
                    if "T{" in text or "t{" in text:
                        continue
                    rel = os.path.relpath(path, REPO_ROOT)
                    for line in text.split("\n"):
                        if brace_eaten(line):
                            found.add((rel, line.rstrip()))
        present = {k for k in BRACE_KNOWN
                   if os.path.exists(os.path.join(REPO_ROOT, k[0]))}
        self.assertEqual(sorted(found - BRACE_KNOWN), [],
                         "braces the transpiling shell would drop (snag 60)")
        self.assertEqual(sorted(present - found), [],
                         "known cases fixed or changed: update BRACE_KNOWN")


if __name__ == "__main__":
    unittest.main()
