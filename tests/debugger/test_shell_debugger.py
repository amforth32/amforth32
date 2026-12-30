#!/usr/bin/env python3
"""Host-side unit tests for the debugger support in tools/amforth-shell.py.

Runs without QEMU or a cross-toolchain:
    python3 -m unittest discover -s tests/debugger -v
"""

from contextlib import redirect_stdout
import importlib.util
from io import StringIO
import os
import tempfile
import unittest


REPO_ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.realpath(__file__))))
SHELL_PATH = os.path.join(REPO_ROOT, "tools", "amforth-shell.py")


def _load_shell_module():
    spec = importlib.util.spec_from_file_location("amforth_shell", SHELL_PATH)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


amforth_shell = _load_shell_module()
AMForth = amforth_shell.AMForth


def make_shell(xt_map=None, ram_areas=None, var_map=None):
    """Build an AMForth instance populated with a deterministic symbol table."""
    with redirect_stdout(StringIO()):
        shell = AMForth()
    shell.progress_callback = lambda *_args: None
    xt_map = xt_map or {
        0x00000A58: "XT_PLUS",
        0x00000BB8: "XT_EXIT",
        0x00001C58: "XT_DOLITERAL",
        0x00004430: "XT_TWO",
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


class TestDebuggerInteractiveResponse(unittest.TestCase):
    def test_normal_response_clears_debugger_flag(self):
        shell = make_shell()
        shell._in_debugger = True
        shell.read_response = lambda: "38  ok"
        out = shell.read_response_interactive()
        self.assertEqual(out, "38  ok")
        self.assertFalse(shell._in_debugger)

    def test_parses_full_debugger_frame_with_symbol_resolution(self):
        shell = make_shell(
            ram_areas={
                0x20001000: "RAM_lower_TASK0_datastack",
                0x20001100: "RAM_upper_TASK0_datastack",
            }
        )
        raw = (
            "|D DS: 2 10 6 \r\n"
            "|D RS: inner+3 outer+5 00000A58+4 200010F8 quit+15 \r\n"
            "|D 20003D60 00000A58 +   <<(IP)<<\r\n"
            "|D 20003D64 00001C58 \r\n"
            "|D 20003D68 00000014 \r\n"
            "|D 20003D6C 00000BB8 \r\n"
            " ok"
        )
        shell.read_response = lambda: raw
        out = shell.read_response_interactive()
        self.assertTrue(shell._in_debugger)
        lines = out.splitlines()
        self.assertEqual(lines[0], "DS(2): 10 6")
        self.assertEqual(
            lines[1],
            "RS(5): inner+3 outer+5 XT_PLUS+4 RAM_upper_TASK0_datastack-8 quit+15",
        )
        self.assertEqual(lines[2], "20003D60 00000A58 +   <<(IP)<<")
        self.assertEqual(lines[3], "20003D64 00001C58 XT_DOLITERAL")
        self.assertEqual(lines[4], "20003D68 00000014")
        self.assertEqual(lines[5], "20003D6C 00000BB8 XT_EXIT")

    def test_empty_data_stack_and_eval_output(self):
        shell = make_shell()
        shell.read_response = lambda: "|D DS: 0 \r\n|D RS: foo+2 \r\n ok"
        out = shell.read_response_interactive()
        self.assertTrue(shell._in_debugger)
        self.assertEqual(out, "DS(0): \nRS(1): foo+2")

        # Expression evaluated inside debugger keeps _in_debugger True and strips '|D '
        shell.read_response = lambda: "|D 42  ok"
        out = shell.read_response_interactive()
        self.assertTrue(shell._in_debugger)
        self.assertEqual(out, "42  ok")

    def test_truncates_deep_data_and_return_stacks(self):
        shell = make_shell()
        ds_items = " ".join(str(i) for i in range(1, 13))
        rs_items = " ".join(f"w{i}+1" for i in range(1, 13))
        raw = f"|D DS: 12 {ds_items}\r\n|D RS: {rs_items}\r\n ok"
        shell.read_response = lambda: raw
        out = shell.read_response_interactive()
        lines = out.splitlines()
        self.assertEqual(lines[0], "DS(12): 1 2 3 4 5 6 7 8 9 10 ... ")
        self.assertEqual(
            lines[1],
            "RS(12): w1+1 w2+1 w3+1 w4+1 w5+1 w6+1 w7+1 w8+1 w9+1 w10+1 ...",
        )

    def test_transition_back_to_normal_after_continue(self):
        shell = make_shell()
        shell.read_response = lambda: "|D DS: 1 7\r\n|D RS: f+2\r\n ok"
        shell.read_response_interactive()
        self.assertTrue(shell._in_debugger)

        shell.read_response = lambda: " ok"
        out = shell.read_response_interactive()
        self.assertFalse(shell._in_debugger)
        self.assertEqual(out, " ok")

    def test_unnamed_xt_with_ip_marker_resolves_symbol(self):
        shell = make_shell()
        raw = (
            "|D DS: 1 12 \r\n"
            "|D RS: inner+4 \r\n"
            "|D 20003D64 00000BB8    <<(IP)<<\r\n"
            "|D 20003D68 00000014    <<(IP)<<\r\n"
            " ok"
        )
        shell.read_response = lambda: raw
        out = shell.read_response_interactive()
        self.assertTrue(shell._in_debugger)
        lines = out.splitlines()
        self.assertEqual(lines[2], "20003D64 00000BB8 XT_EXIT    <<(IP)<<")
        self.assertEqual(lines[3], "20003D68 00000014    <<(IP)<<")

    def test_multiline_eval_output_preserves_continuation_lines(self):
        shell = make_shell()
        shell._in_debugger = True
        shell.read_response = lambda: "|D 1 \r\n2 \r\n3  ok"
        out = shell.read_response_interactive()
        self.assertTrue(shell._in_debugger)
        self.assertEqual(out, "1 \n2 \n3  ok")

    def test_eval_error_clears_debugger_flag_and_preserves_error_lines(self):
        shell = make_shell()
        shell._in_debugger = True
        shell.read_response = (
            lambda: "|D BT: [T0 -13] 20003D60\r\nundefined word ?? -13 4 \r"
        )
        out = shell.read_response_interactive()
        self.assertFalse(shell._in_debugger)
        self.assertEqual(out, "BT: [T0 -13] 20003D60\nundefined word ?? -13 4 ")

    def test_eval_itc_lines_resolve_unnamed_xts(self):
        shell = make_shell()
        shell._in_debugger = True
        shell.read_response = lambda: (
            "|D |D 20003D60 00000A58 +   <<(IP)<<\r\n"
            "|D 20003D64 00000BB8 \r\n"
            " ok"
        )
        out = shell.read_response_interactive()
        self.assertTrue(shell._in_debugger)
        self.assertEqual(
            out.splitlines(),
            [
                "20003D60 00000A58 +   <<(IP)<<",
                "20003D64 00000BB8 XT_EXIT",
                " ok",
            ],
        )


class TestLoadSymbols(unittest.TestCase):
    def _empty_shell(self, sym_file):
        with redirect_stdout(StringIO()):
            shell = AMForth()
        events = []
        shell.progress_callback = lambda typ, ln, msg: events.append((typ, msg))
        shell._sym_file = sym_file
        return shell, events

    def test_loads_xt_ram_and_var_symbols_skipping_abs_and_malformed(self):
        sample = "\n".join([
            "# header / malformed line",
            "",
            "0x0003e000 g       *ABS*\t00000000 RAM_SIZE",
            "0x80040000 g       *ABS*\t00000000 RAM_ORIGIN",
            "0x00000a58 l       amforth\t00000000 XT_PLUS",
            "0x00000bb8 l       amforth\t00000000 XT_EXIT",
            "0x20000810 l       amramlo\t00000000 RAM_lower_TASK0_userarea",
            "0x20000890 l       amramlo\t00000000 RAM_upper_TASK0_userarea",
            "0x20001bb4 l       amramlo\t00000000 IN_ISRQ_ram",
            "0x20001bb4 l       amramlo\t00000000 DUP_ADDR_ram",
            "0x20001bbc l       amramlo\t00000000 STATE_ram",
            "0x20001cd0 l       amramlo\t00000000 RAM_WORDLIST_ram",
            "0x20001d48 g       amramlo\t00000000 RAM_upper_ramlo",
            "not-a-symbol-line",
        ]) + "\n"
        with tempfile.TemporaryDirectory() as tmpdir:
            sym_path = os.path.join(tmpdir, "amforth.sym")
            with open(sym_path, "w", encoding="utf-8") as f:
                f.write(sample)
            shell, events = self._empty_shell(sym_path)
            shell._load_symbols()

            self.assertEqual(shell._xt_addresses, [0x00000A58, 0x00000BB8])
            self.assertEqual(shell._xt_symbols, ["XT_PLUS", "XT_EXIT"])
            # *ABS* RAM_SIZE/RAM_ORIGIN skipped; RAM_WORDLIST_ram categorized as RAM_
            self.assertEqual(
                shell._ram_area_symbols,
                [
                    "RAM_lower_TASK0_userarea",
                    "RAM_upper_TASK0_userarea",
                    "RAM_WORDLIST_ram",
                    "RAM_upper_ramlo",
                ],
            )
            # Duplicate/non-increasing _ram address skipped
            self.assertEqual(shell._var_addrs, [0x20001BB4, 0x20001BBC])
            self.assertEqual(shell._var_symbols, ["IN_ISRQ_ram", "STATE_ram"])
            self.assertTrue(any(typ == "Information" for typ, _ in events))

            # Second call is a no-op once symbols are loaded
            count = len(events)
            shell._load_symbols()
            self.assertEqual(len(events), count)

    def test_missing_symbol_file_clears_cache_and_reports_error(self):
        with tempfile.TemporaryDirectory() as tmpdir:
            missing = os.path.join(tmpdir, "no-such.sym")
            shell, events = self._empty_shell(missing)
            shell._load_symbols()
            self.assertEqual(shell._xt_addresses, [])
            self.assertEqual(shell._xt_symbols, [])
            self.assertTrue(any(typ == "Error" for typ, _ in events))


class TestTranslateAddress(unittest.TestCase):
    def test_var_map_exact_matches_including_last_and_inside_ram_range(self):
        shell = make_shell(
            ram_areas={
                0x20001990: "RAM_lower_trace_stack",
                0x20001B98: "RAM_upper_trace_stack",
                0x20001D48: "RAM_upper_ramlo",
            },
            var_map={
                0x20001BB4: "IN_ISRQ_ram",
                0x20001BBC: "STATE_ram",
                0x20001BE8: "_PROMPTERROR_ram",
            },
        )
        self.assertEqual(shell._translate_address("20001BB4"), "IN_ISRQ_ram")
        self.assertEqual(shell._translate_address("20001BBC+4"), "STATE_ram+4")
        # Last entry in _var_addrs must still match
        self.assertEqual(shell._translate_address("20001BE8"), "_PROMPTERROR_ram")
        self.assertEqual(shell._translate_address("20001BE8+2"), "_PROMPTERROR_ram+2")

    def test_ram_area_exact_positive_and_stack_negative_offsets(self):
        shell = make_shell(
            ram_areas={
                0x20000810: "RAM_lower_TASK0_userarea",
                0x20000890: "RAM_upper_TASK0_userarea",
                0x20001000: "RAM_lower_TASK0_datastack",
                0x20001100: "RAM_upper_TASK0_datastack",
            }
        )
        self.assertEqual(shell._translate_address("20000810"), "RAM_lower_TASK0_userarea")
        self.assertEqual(shell._translate_address("20000820"), "RAM_lower_TASK0_userarea+16")
        self.assertEqual(shell._translate_address("200010F8"), "RAM_upper_TASK0_datastack-8")
        # Exact match on the final RAM_ symbol
        self.assertEqual(shell._translate_address("20001100"), "RAM_upper_TASK0_datastack")

    def test_xt_unknown_and_non_hex_tokens(self):
        shell = make_shell()
        self.assertEqual(shell._translate_address("00000A58"), "XT_PLUS")
        self.assertEqual(shell._translate_address("00000A58+3"), "XT_PLUS+3")
        # Non-exact XT address and out-of-range addresses return None
        self.assertIsNone(shell._translate_address("00000A5C"))
        self.assertIsNone(shell._translate_address("DEADBEEF"))
        # Word names (even starting with uppercase hex letters) are not treated as addresses
        self.assertIsNone(shell._translate_address("ADD+1"))
        self.assertIsNone(shell._translate_address("B-word"))
        self.assertEqual(
            shell._translate_addresses(["00000BB8", "DEADBEEF", "ADD+1", "foo+2"]),
            ["XT_EXIT", "DEADBEEF", "ADD+1", "foo+2"],
        )


if __name__ == "__main__":
    unittest.main()
