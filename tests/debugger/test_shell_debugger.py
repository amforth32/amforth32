#!/usr/bin/env python3
"""Host-side unit tests for the debugger support in tools/amforth-shell.py.

Runs without QEMU or a cross-toolchain:
    python3 -m unittest discover -s tests/debugger -v
"""

from contextlib import redirect_stdout
import importlib.util
from io import StringIO
import os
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


if __name__ == "__main__":
    unittest.main()
