#!/usr/bin/env python3
#
# pySerial based upload & interpreter interaction module for amforth.
#
# Copyright 2011 Keith Amidon (camalot@picncipark.org)
#
# This program is free software: you can redistribute it and/or modify
# it under the terms of the GNU General Public License version 2 as
# published by the Free Software Foundation.
#
# This program is distributed in the hope that it will be useful,
# but WITHOUT ANY WARRANTY; without even the implied warranty of
# MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
# GNU General Public License for more details.
#
# You should have received a copy of the GNU General Public License
# along with this program.  If not, see <http://www.gnu.org/licenses/>.
#
# Patcher remarks:
# ================
# 
# This uploader saves dictionary space and words clutter by substituting
# uC register names and application constants with numbers. The
# appl_defs.frt (Forth) file in the application's local directory
# provides the constant definitions. In appl_defs.frt put each constant
# on a line of its own. The first line, if it begins with a backslash
# comment, would be echoed to the screen when uploading the Forth
# code. It is recommended to place in appl_defs.frt global constant
# definitions which would affect compilation of the library and the
# project code. For example:
#
# \ Project Name
# $d5 constant CRC8MSB
# 10 constant max_number_of_users
#
# Invoke the shell with the argument --log log.frt to collect the lines
# which were uploaded to the AmForth system that received an " ok"
# response (log.frt is just a file-name example). This file can later be
# uploaded to another system using a tool simpler than the shell. Leave
# the shell by #exit to close log.frt properly.
#
# Invoke the shell with the argument --rtscts to enable serial port
# RTS/CTS hardware handshake connection.
# 
# =====================================================================
# DOCUMENTATION
# =====================================================================
# This module module may be used as a script or imported for use as a
# part of a larger python program.
#
# Script Usage
# ------------
# When used as a script this module provides two main functions, the
# ability to reliably upload files to the amforth interpreter and an
# interpreter interaction mode with line editing, word completion and
# previous input history.  For information on how to access these
# features when invoking the module as a script, execute it with the
# --help option and read the following sections on the interaction
# protocol and local directives.
#
#
# Host Search Paths
# -----------------
# The shell searches directories from AMFORTH_LIB (a colon-separated list)
# and directories added with -I. If AMFORTH_LIB is unset, the default list is
# ., examples, lib, src, ~/core/src, and tests. Each selected directory is
# searched for files, skipping ignored directories like .git, .github, build,
# dist, tools, and toolchain.

# A path beginning with ~/ is relative to the AmForth source root. Absolute
# paths are used as given. The path . (and paths beginning with ./) is relative
# to the current working directory only. Other relative paths are tried from
# the current directory upward through each parent to the AmForth root, with
# nearer directories taking precedence. A * component matches any directory
# and ** component matches recursively within each of those base directories.
# For example, src can match arm/src when the current directory is below arm/,
# and **/examples can find nested examples directories from each base.
#
#
# Interaction Protocol
# --------------------
# The amforth interaction protocol used by this module is to send a
# line to amforth character by character, reading the echos as quickly
# as possible.  Once the entire line has been sent it then reads the
# response up until the " ok" prompt or a prompt that looks like an
# error response.  The character by character handling of echos
# appears to eliminate unexpected device resets when compared to the
# line by line method used by previous tools, possibly by eliminating
# the possibility of serial tx overrun on the device.
#
# To further optimize interaction with the device lines are evaluated
# before sending and redundant whitespace is compressed out.  Lines
# which are all whitespace or whitespace and comments are not sent and
# the next line is handled.
#
#
# Local Directives
# ----------------
# A number of special directives are supported which instruct the
# script to do something and are handled locally without being sent to
# amforth.  Directives may be specified within comments or outside
# comments as controlled by the "#directive" directive.  They must be
# the only contents of a line or they will be ignored.  The directives
# include:
#
#   #include <file>
#       Upload the named <file> before proceeding further.
#
#   #require <file>
#       Like #include but would skip if <file> was already uploaded
#       during the shell session.
#
#   #cd <dir>
#       Change the current local directory to the location specified.
#       During uploads, this directive affects the current file and
#       files it includes.  Once the current file is complete the old
#       value will be restored.
#
#   #directive <config>
#       Change how directives are discovered.  The valid values for
#       <config> are:
#             none : Stop looking for any directives
#             commented : Only look for directives within comments
#                   Commented directives must be the first word of the
#                   comment.  The remaining text in the comment is the
#                   argument provided to the directive.  There must
#                   not be any other non-whitespace text other than
#                   the comment start and (if required) end characters
#                   and the directive and any directive argument on a
#                   commented directive line.  If any other text is
#                   present on the line an error will be generated.
#             uncommented : Only look for directives outside comments.
#                   Uncommented directives must be the first word of a
#                   line and extend to the end of the line.  If a
#                   directive name exists in a subsequent word of a
#                   line it will be sent to the interpreter as a word
#                   like any other.
#             all : Allow both commented and uncommented directives.
#                   This is the default.
#       During uploads, this directive affects the current file and
#       files it includes.  Once the current file is complete the old
#       value will be restored.
#
#   #timeout <float>
#       Change the timeout value to <float> seconds.  Fractional
#       values are supported.  During uploads, this directive affects
#       the current file and files it includes.  Once the current file
#       is complete the old value will be restored.
#
#   #timeout-next <float>
#       Change the timeout value for the next line sent to the
#       interpreter to <float> seconds.  Fractional values are
#       supported.  The timeout returns to its previous value after
#       the next line is sent to the interpreter.  If this directive
#       is encountered as the very last line of an upload file it will
#       have no effect.
#
#   #error-on-output [<yes-or-no>]
#       Controls whether an error is generated if unexpected output
#       occurs during an upload.  The default is yes.  This directive
#       can not be used in interactive mode as it would not have any
#       effect. During uploads it affects the rest of the current file
#       and any files it includes.  The argument is optional.  If not
#       given it is assumed to be "yes".
#
#   #ignore-error [<yes-or-no>]
#       Ignore any error that occurs later in the current upload file
#       or a file it includes.  The argument is optional.  If given
#       the behavior is set as specified.  If not given it is assumed
#       to be "yes".
#
#   #ignore-error-next [<yes-or-no>]
#       Ignore any error that occurs on the next line.  The argument
#       is optional.  If given the behavior is set as specified.  If
#       not given it is assumed to be "yes".
#
#   #expect-output-next [<regexp>]
#       Expect specific output on the next line.  The argument is
#       optional.  If it is not specified a default regular expression
#       of ".*" (match everything) is assumed.  This overrides the
#       #error-on-output directive.  An error is raised if the output
#       doesn't match the regular expression.  It will be ignored if
#       #ignore-error is yes.  Use of this directive without an
#       argument is the way to prevent an error on output when
#       #error-on-output is yes
#
#   #start-string-word <word>
#       Add a word that starts a string.  The string will end when a
#       double quote character is read.
#
#   #quote-char-word <word>
#       Add a word that quotes the immediately next word
#
#   #interact
#       Start an interactive session before proceeding with file upload.
#       This only makes sense during a file upload.
#
#   #edit [<filename>]
#       Edit a file.  The filename is optional.  If it is provided the
#       named file will be edited.  If it is not provided and the last
#       upload ended in an error the file that had the error will be
#       edited at the location of the error.  If there was no previous
#       upload or the last upload completed successfully but an #edit
#       directive was previously issued with a filename, edit the file
#       previously named.  Finally, if none of these apply an error is
#       printed.  The editor used can be specified with the --editor
#       option when starting the program or through the EDITOR
#       environment variable.
#
#   #transpile <filename>
#       Transpile a Forth source file (.tpf, .f, .frt, .fr, .fs, or .fth), or
#       pass an assembler target file (.s or .S) from a words directory
#       to transpile the source named by its provenance header.  A ~/ prefix
#       on the filename path is relative to the AmForth root; other relative
#       filenames are relative to the current working directory.
#       A simple filename without an extension is matched against both
#       source and target indexes; multiple matches prompt for a selection.
#       During transpilation, { ... } and {{ ... }} mark pass-through
#       output. The markers may occur anywhere in a non-comment line; they and common
#       leading indentation are omitted. Delimiter-only lines are retained
#       as blank lines to preserve the source line count.
#       Pass-through content is not sent to amforth but included in transpiled output.
#       From the command line: --transpile <filename> [--to <file>]; --to
#       writes that output to <file> alone (progress stays on stdout).
#
#   #update-words
#       This directive is only available in an interactive session.
#       It cause the interaction code to reload the list of words used
#       for completion from the amforth interpreter.  Typically it is
#       not required as words are updated automatically when the
#       session starts and any time a file is uploaded as a results of
#       a #include directive.  The case where it is required is when
#       completion is needed for words defined interactively during
#       the session.
#
#   #update-cpu
#       This directive is only available in an interactive session.
#       It causes the interaction code to read the controller name
#       from the device and tries to load a specific python module
#       which contains names for registers and addresses. These names
#       can be used in forth code and get replace with the corresponding
#       numbers.
#
#   #stack
#       This directive is only available in an interactive session.
#       #stack toggles whether the current state of the mcu data
#       stack is displayed to the left of the input prompt > The
#       default is not to display.
#
#   #exit
#       Exit an interactive session or the current upload immediately.
#       If encountered during an upload, no further lines from the
#       file will be processed.
#
#
# Programmatic Usage
# ------------------
# For programmatic usage, a single class named AMForth is provided.
# It can be instantiated with no arguments but typically a serial port
# device and port speed will be provided as the defaults are unlikely
# to be correct.
#
# Once an instance is obtained, and connected the high-level entry
# points are the "upload_file" and "interact" methods, the former
# uploading a file to the AMForth interperter and the latter providing
# an interative interpreter shell with command history and word
# completion.  These methods provide progress information in various
# cases by calling the function stored in the "progress_callback"
# property with three arguments, the type of progress being reported,
# a line number if available (otherwise it is None) and a message with
# further information.  The default progress callback prints this
# information to the screen in a terse format.  Other programs may
# wish to replace this with their own progress presentation function.
#
# Low-level interaction with the AMForth interpreter would typically
# use the "send_line" and "read_response" methods.  Before these can
# be used the serial connection must be established.  The
# serial_connected property indicates whether a connection currently
# exists.  A good way to obtain a connection and rule out errors in
# serial communication is to call "find_prompt" which ensures the
# existence of a serial connection and sends a newline to the AMForth
# interperter and watches for the echo.  This is usually the best way
# of establishing a connection but the "serial_connect" method will
# open a connection without sending anything if that is required.
#
# Elimination of whitespace and discovery of directives (see below) is
# provided through the "preprocess_line" method and directives that
# have common implementations can be handled with the
# "handle_common_directives" method.

# TODO: - Update comments on most functions explaining what they do.

import argparse
import atexit
import bisect
import copy
from contextlib import redirect_stdout
from datetime import datetime
import glob
import os
import re
import readline
import serial
from io import StringIO
import subprocess
import sys
import textwrap
import traceback
import platform

class AMForthException(Exception):
    pass

class Behaviors(object):
    """Stores the processing behavior active for one file or one input line.

    A behavior contains shell configuration that is scoped to an operation:
    working directory, filename, serial timeout, directive handling, output
    validation, and Forth words that introduce strings or character literals.
    Copies of this object allow a directive to override behavior for the
    current file or for only the next line without changing the defaults.
    """
    def __init__(self):
        self.working_directory = os.getcwd()
        self.filename = None
        self.timeout = 15.0
        self.quote_char_words = ["[char]", "char"]
        self.start_string_words = ['s"', '."', 'abort"']
        self.error_on_output = True
        self.ignore_errors = False
        self.directive_uncommented = True
        self.directive_commented = True
        self.expected_output_regexp = None

    @property
    def directive_config(self):
        "Get the current directive configuration"
        if self.directive_uncommented:
            if self.directive_commented:
                return "all"
            else:
                return "uncommented"
        else:
            if self.directive_commented:
                return "commented"
            else:
                return "none"

    @directive_config.setter
    def directive_config(self, value):
        "Set the directive configuration"
        if value == "none":
            self.directive_uncommented = False
            self.directive_commented = False
        elif value == "all":
            self.directive_uncommented = True
            self.directive_commented = True
        elif value == "uncommented":
            self.directive_uncommented = True
            self.directive_commented = False
        elif value == "commented":
            self.directive_uncommented = False
            self.directive_commented = True
        else:
            raise AMForthException("Unknown directive config: %s" % value)


class BehaviorManager(object):
    """Determines and scopes the behavior used while processing shell input.

    The manager holds the command-line defaults and tracks behavior changes
    established by directives.  Nested file uploads receive a copy of the
    caller's behavior, while one-line overrides are applied by advance_line()
    and expire after that line.  This keeps the lifetime and precedence rules
    for behavior directives out of AMForth's serial and file-transfer code.
    """
    def __init__(self):
        self.default_behavior = Behaviors()
        self.clear()

    def clear(self):
        "Clear out accumulated behavior"
        self._next_line_behavior = None
        self._current_line_behavior = None
        self._file_behaviors = []

    @property
    def current_behavior(self):
        """The behavior currently in effect"""
        if self._current_line_behavior:
            return self._current_line_behavior
        elif self._file_behaviors:
            return self._file_behaviors[0]
        else:
            return self.default_behavior

    def advance_line(self):
        """Call when changing to the next line"""
        self._current_line_behavior = self._next_line_behavior
        self._next_line_behavior = None

    def push_file(self, filename):
        """Call when starting processing a new nested file"""
        behavior = copy.deepcopy(self.current_behavior)
        behavior.filename = filename
        self._file_behaviors.insert(0, behavior)

    def pop_file(self):
        """Call when returning from a nested file"""
        del(self._file_behaviors[0])

    @property
    def next_line_behavior(self):
        """The behavior to use for the next line"""
        return self._next_line_behavior

    @next_line_behavior.setter
    def next_line_behavior(self, behavior):
        self._next_line_behavior = behavior

    @property
    def current_file_behavior(self):
        """The behavior for the current file.

        Will raise an exception if there is no file currently."""
        return self._file_behaviors[0]

    @current_file_behavior.setter
    def current_file_behavior(self, behavior):
        self._file_behaviors[0] = behavior


class AMForth(object):
    """Interact with an AMForth target through a serial connection.

    This class owns command-line startup, file uploads, interactive input,
    response handling, host-side directives, source transpiling, and cached
    information about the target and host file system.
    """

    amforth_error_cre = re.compile(r" \?\? -\d+ \d+ \r\n> $")
    upload_directives = [
        "#cd", "#require", "#include", "#directive", "#ignore-error",
        "#ignore-error-next", "#error-on-output", "#expect-output-next",
        "#string-start-word", "#quote-char-word",
        "#timeout", "#timeout-next", "#interact", "#exit"
        ]
    interact_directives = [
        "#cd", "#edit", "#require", "#include", "#directive", "#ignore-error",
        "#error-on-output", "#string-start-word", "#quote-char-word",
        "#timeout", "#timeout-next", "#update-words", "#exit",
        "#update-cpu", "#update-files" , "#stack", "#show-symbols", "#transpile"
        ]
    # standard words are usually uppercase, but amforth needs
    # them in lowercase.
    stdwords = [
        # *** Wordset BLOCK
        "BLK","BLOCK","BUFFER","EVALUATE","FLUSH","LOAD","SAVE-BUFFERS",
        "UPDATE",
        # *** Wordset BLOCK-EXT
        "EMPTY-BUFFERS","LIST","REFILL","SCR","THRU",
        # *** Wordset CORE
        "#S","*/MOD","+LOOP","/MOD","0<","0=","1+","1-","2!",
        "2*","2/","2@","2DROP","2DUP","2OVER","2SWAP",">BODY",
        ">IN",">NUMBER",">R","?DUP","ABORT","ABORT\"","ABS",
        "ACCEPT","ALIGN","ALIGNED","ALLOT","AND","BASE","BEGIN",
        "BL","C!","C,","C@","CELL+","CELLS","CHAR","CHAR+",
        "CHARS","CONSTANT","COUNT","CR","CREATE","DECIMAL",
        "DEPTH","DO","DOES>","DROP","DUP","ELSE","EMIT","ENVIRONMENT?",
        "EVALUATE","EXECUTE","EXIT","FILL","FIND","FM/MOD",
        "HERE","HOLD","I","IF","IMMEDIATE","INVERT","J","KEY",
        "LEAVE","LITERAL","LOOP","LSHIFT","M*","MAX","MIN",
        "MOD","MOVE","NEGATE","OR","OVER","POSTPONE","QUIT",
        "R>","R@","RECURSE","REPEAT","ROT","RSHIFT","S\"","S>D",
        "SIGN","SM/REM","SOURCE","SPACE","SPACES","STATE","SWAP",
        "THEN","TYPE","U.","U<","UM*","UM/MOD","UNLOOP","UNTIL",
        "VARIABLE","WHILE","WORD","XOR","[CHAR]",
        # *** Wordset CORE-EXT
        ".R","0<>",
        "0>","2>R","2R>","2R@",":NONAME","?DO","AGAIN","C\"",
        "CASE","COMPILE,","ENDCASE","ENDOF","ERASE","FALSE",
        "HEX","MARKER","NIP","OF","PAD","PARSE","PICK","REFILL",
        "RESTORE-INPUT","ROLL","SAVE-INPUT","SOURCE-ID","TO",
        "TRUE","TUCK","U.R","U>","UNUSED","VALUE","WITHIN",
        "[COMPILE]",
        # *** Wordset CORE-EXT-obsolescent
        "#TIB","CONVERT","EXPECT","QUERY","SPAN",
        "TIB",
        # *** Wordset DOUBLE
        "2CONSTANT","2LITERAL","2VARIABLE","D+","D-",
        "D.","D.R","D0<","D0=","D2*","D2/","D<","D=","D>S",
        "DABS","DMAX","DMIN","DNEGATE","M*/","M+",
        # *** Wordset DOUBLE-EXT
        "2ROT","DU<",
        # *** Wordset EXCEPTION
        "CATCH","THROW",
        # *** Wordset EXCEPTION-EXT
        "ABORT","ABORT\"",
        # *** Wordset FACILITY
        "AT-XY","KEY?","PAGE",
        # *** Wordset FACILITY-EXT
        "EKEY","EKEY>CHAR","EKEY?","EMIT?","MS","TIME&DATE",
        # *** Wordset FILE
        "BIN","CLOSE-FILE","CREATE-FILE","DELETE-FILE","FILE-POSITION",
        "FILE-SIZE","INCLUDE-FILE","INCLUDED","OPEN-FILE","R/O",
        "R/W","READ-FILE","READ-LINE","REPOSITION-FILE","RESIZE-FILE",
        "S\"","SOURCE-ID","W/O","WRITE-FILE","WRITE-LINE",
        # *** Wordset FILE-EXT
        "FILE-STATUS",
        "FLUSH-FILE","REFILL","RENAME-FILE",
        # *** Wordset FLOAT
        ">FLOAT","D>F",
        "F!","F*","F+","F-","F/","F0<","F0=","F<","F>D","F@",
        "FALIGN","FALIGNED","FCONSTANT","FDEPTH","FDROP","FDUP",
        "FLITERAL","FLOAT+","FLOATS","FLOOR","FMAX","FMIN",
        "FNEGATE","FOVER","FROT","FROUND","FSWAP","FVARIABLE",
        "REPRESENT",
        # *** Wordset FLOAT-EXT
        "DF!","DF@","DFALIGN","DFALIGNED","DFLOAT+",
        "DFLOATS","F**","F.","FABS","FACOS","FACOSH","FALOG",
        "FASIN","FASINH","FATAN","FATAN2","FATANH","FCOS","FCOSH",
        "FE.","FEXP","FEXPM1","FLN","FLNP1","FLOG","FS.","FSIN",
        "FSINCOS","FSINH","FSQRT","FTAN","FTANH","F~","PRECISION",
        "SET-PRECISION","SF!","SF@","SFALIGN","SFALIGNED","SFLOAT+",
        "SFLOATS",
        # *** Wordset LOCAL
        "(LOCAL)","TO",
        # *** Wordset LOCAL-EXT
        "LOCALS|",
        # *** Wordset MEMORY
        "ALLOCATE","FREE",
        "RESIZE",
        # *** Wordset SEARCH
        "DEFINITIONS","FIND","FORTH-WORDLIST","GET-CURRENT",
        "GET-ORDER","SEARCH-WORDLIST","SET-CURRENT","SET-ORDER",
        "WORDLIST",
        # *** Wordset SEARCH-EXT
        "ALSO","FORTH","ONLY","ORDER","PREVIOUS",
        # *** Wordset STRING
        "-TRAILING","/STRING","BLANK","CMOVE","CMOVE>","COMPARE",
        "SEARCH","SLITERAL",
        # *** Wordset TOOLS
        ".S","DUMP","SEE","WORDS",
        # *** Wordset TOOLS-EXT
        ";CODE",
        "AHEAD","ASSEMBLER","BYE","CODE","CS-PICK","CS-ROLL",
        "EDITOR","STATE","[ELSE]","[IF]","[THEN]",
        # *** Wordset TOOLS-EXT-obsolescent
        "FORGET",
        # *** Tester wordset
        "T{", "}T",
    ]
    def __init__(self, serial_port="/dev/amforth", rtscts=False, speed=38400):
        """Initialize shell state, without opening the serial connection."""
        self.debug = False
        self.max_line_length = 100
        self.progress_callback = self.print_progress
        self.editor = None
        self._serial_port = serial_port
        self._serial_rtscts = rtscts
        self._serial_speed = speed
        self._serialconn = None
        self._encoding = 'latin1'
        self._readline_initialized = False
        self._amforth_dp = None
        self._filedirs = {}
        self._word_files = {}
        self._search_path = []
        self._uploaded = set()
        self._update_uploaded = False
        self._amforth_words = []
        self._amforth_regs  = {}
        self._amforth_cpu = ""
        self._show_stack = False 
        self._amforth_stack = ""
        self.tee=None  # subprocess
        self._tee=None # file name
        self._log=None # uploaded Forth log file
        self._last_error = ()
        self._last_edited_file = None
        self._config = BehaviorManager()
        self._amforth_root = os.path.dirname(os.path.dirname(os.path.realpath(__file__)))
        if "AMFORTH_LIB" in os.environ:
            self._search_list = os.environ["AMFORTH_LIB"].split(":")
        else:
            self._search_list=[".", "examples", "lib", "src", "~/core/src", "tests"]

        self._transpiling = False # set to True when excuting transpile_file()
        self._transpile_files = [] # files requested via --transpile CLI option
        self._transpile_to = [] # output files for --transpile, by position (--to)
        self._in_debugger = False # indicates whether the debugger is active (based on the response)
        self._sym_file = None # path to symbol table file
        # XT symbols
        self._xt_addresses = [] # array of addresses for bisect searching
        self._xt_symbols = [] # array of names for mapping bisect results
        self._tp_session = {} # XT address -> name of words transpiled this session
        # RAM area symbols
        self._ram_area_addrs = [] # array of addresses for bisect searching
        self._ram_area_symbols = [] # array of names for mapping bisect results
        # Variable, defer, value RAM address symbols
        self._var_addrs = [] # array of addresses for bisect searching
        self._var_symbols = [] # array of names for mapping bisect results
        # define application constants to substitute
        try:
            ad_file = open("appl_defs.frt")
            ad_line = ad_file.readline()
            ad_mat = re.match(r"^\\\\\s+(\S.*)\n", ad_line)
            if ad_mat:
                self.progress_callback("Information", None, "appl_defs: " + ad_mat.group(1))
            ad_pat=re.compile(r"^\s*(\S+)\s+constant\s+(\S+)\s")
            ad_def = {}
            while ad_line:
                ad_mat = ad_pat.match(ad_line)
                if ad_mat:
                    ad_def[ad_mat.group(2)] = ad_mat.group(1)
                ad_line = ad_file.readline()
        except:
            ad_def = {}
        self.progress_callback("Information", None, "appl_defs: %d loaded" % len(ad_def))
        self._appl_defs = ad_def

    @property
    def serial_port(self):
        "Serial port device attached to AMForth"
        return self._serial_port

    @serial_port.setter
    def serial_port(self, value):
        """Set the serial port device attached to AMForth

        If the value provided is different than the current value any
        existing serial connection will be closed and a new connection
        opened."""
        if self._serial_port != value:
            self._serial_port = value
            self.serial_reconnect()

    @property
    def serial_rtscts(self):
        "RTS/CTS enable of serial connection to AMForth"
        return self._serial_rtscts

    @serial_rtscts.setter
    def serial_rtscts(self, value):
        """Set RTS/CTS flow control and reconnect if it changes."""
        if self._serial_rtscts != value:
            self._serial_rtscts = value
            self.serial_reconnect()

    @property
    def serial_speed(self):
        "Speed of the serial connection to AMForth"
        return self._serial_speed

    @serial_speed.setter
    def serial_speed(self, value):
        """Set the serial baud rate and reconnect if it changes."""
        if self._serial_speed != value:
            self._serial_speed = value
            self.serial_reconnect()

    @property
    def serial_connected(self):
        "Boolean status for whether currently connected to AMForth"
        return self._serialconn is not None

    def main(self):
        "Main function called when module is used as a script"
        upload_files, interact = self.parse_arg()
        try:
            if self._tee is not None:
                behavior = self._config.current_behavior
                behavior.error_on_output = False
                self.tee = subprocess.Popen(["tee",self._tee],stdin=subprocess.PIPE)
                behavior.error_on_output = False
                os.dup2(self.tee.stdin.fileno(),sys.stdout.fileno())
                os.dup2(self.tee.stdin.fileno(),sys.stderr.fileno())
                atexit.register(self.tee.kill)
            for fn in upload_files:
                if fn == "-":
                    self.interact()
                else:
                    self.upload_file(fn, install=True)
            for i, fn in enumerate(self._transpile_files):
                to = self._transpile_to[i] if i < len(self._transpile_to) else None
                self.transpile_file(fn, to)
            if interact:
                self.interact()
        except AMForthException:
            return 1
        except KeyboardInterrupt:
            print( "\nBye bye")
        except Exception as e:
            print( "\n---- Unexpected exception ----")
            traceback.print_exc()
            return 1
        finally:
            self.serial_disconnect()
            if self._log:
                self._log.close()
        return 0

    def parse_arg(self):
        "Argument parsing used when module is used as a script"
        parser = argparse.ArgumentParser(description="Interact with AMForth",
             epilog="""
The environment variable AMFORTH_LIB can be set with to a colon (:) separated
list of directories that are recursivly searched for file names. If not set,
the current work directory is used instead.

The script assumes to be located in the standard amforth installation under
the tools/ directory. It uses files from the core/devices directories for
additional definitions (e.g. register names)
"""
        )
        parser.add_argument("--timeout", "-t", action="store",
            type=float, default=15.0,
            help="Response timeout (seconds, float value)")
        parser.add_argument("--port", "-p", action="store",
            type=str, default=self.serial_port,
            help="Serial port name or PySerial URL (for example socket://127.0.0.1:4444)")
        parser.add_argument("--rtscts", action="store_true",
            default=self.serial_rtscts, help="Serial port RTS/CTS enable")
        parser.add_argument("--speed", "-s", action="store",
            type=int, default=self.serial_speed, help="Serial port speed")
        parser.add_argument("--tee", action="store",
            default=None, help="copy session stdout to file")
        parser.add_argument("--log", type=argparse.FileType('w'),
                            help="Uploaded Forth log-file")
        parser.add_argument("--line-length", "-l", action="store",
            type=int, default=self.max_line_length,
            help="Maximum length of amforth input line")
        parser.add_argument("--interact", "-i", action="store_true",
            help="Enter interactive prompt after upload")
        parser.add_argument("--directive", "-d", action="store",
            default="all",
            help="Local directive configuration (where found)")
        parser.add_argument("--editor", action="store",
            default = os.environ.get("EDITOR", None),
            help="Editor to use for #edit directive")
        parser.add_argument("--no-error-on-output", action="store_true",
            help="Indicate an error if upload causes output")
        parser.add_argument("--ignore-error", action="store_true",
            help="Ignore errors during upload (not recommended)")
        parser.add_argument("--debug-serial", action="store_true",
            help="Output extra info about serial transfers in stderr")
        parser.add_argument("--Include", "-I", action="append",
            help="Add Include directory")
        parser.add_argument("--uploaded-wl", "-U", action="store_true", default=False,
            help="Keep the list of uploaded filenames in the dictionary.")
        parser.add_argument("--encoding", "-e", action="store", default="latin1",
            help="Serial port encoding (default: latin1)")
        parser.add_argument("--sym-file", action="store", default="amforth.sym",
            help="Symbol table file (default amforth.sym)")
        parser.add_argument("--transpile", action="append", default=[],
            help="Transpile a Forth source file (or target .s file) and print/update output")
        parser.add_argument("--to", action="append", default=[],
            help="Write the output of the --transpile in the same position to this file")

        parser.add_argument("files", nargs="*", help="may be found via the environment variable AMFORTH_LIB")
        arg = parser.parse_args()
        self.debug = arg.debug_serial
        self.max_line_length = arg.line_length
        self._serial_port = arg.port
        self._serial_rtscts = arg.rtscts
        self._serial_speed = arg.speed
        self._log = arg.log
        self._tee = arg.tee
        self._update_uploaded = arg.uploaded_wl
        self.editor = arg.editor
        self._encoding = arg.encoding
        self._sym_file = arg.sym_file
        self._transpile_files = arg.transpile
        if len(arg.to) > len(arg.transpile):
            parser.error("more --to than --transpile")
        self._transpile_to = [os.path.abspath(t) for t in arg.to]
        if arg.Include:
            self._search_list.extend(arg.Include)
        behavior = self._config.current_behavior
        behavior.error_on_output = not arg.no_error_on_output
        behavior.directive_config = arg.directive
        behavior.timeout = arg.timeout
        behavior.ignore_errors = arg.ignore_error
        return arg.files, (arg.interact or (len(arg.files) == 0 and len(arg.transpile) == 0))

    def serial_connect(self, port=None, rtscts=None, speed=None):
        """Connect to AMForth through a serial port or supported PySerial URL.

        The port and speed argument are optional.  If not specified
        the current values set in the object are used.  These will be
        the defaults if the have not been changed.  If either is
        specified corresponding property of the instance will be
        updated to the new value.

        This is safe to call even if a connection already exists as
        existing an existing connection will be closed before the new
        connection is made."""
        if port != None:
            self.serial_port = port
        if rtscts != None:
            self.serial_rtscts = rtscts
        if speed != None:
            self.serial_speed = speed
        if self._serialconn:
            self.serial_disconnect()
        try:
            timeout = self._config.current_behavior.timeout
            self._serialconn = serial.serial_for_url(self.serial_port,
                                                     self.serial_speed,
                                                     serial.EIGHTBITS,
                                                     serial.PARITY_NONE,
                                                     serial.STOPBITS_ONE,
                                                     timeout, False,
                                                     self.serial_rtscts,
                                                     None, False)
        except (serial.SerialException, OSError) as e:
            raise AMForthException("Connection failure: %s" % str(e))

    def serial_disconnect(self):
        """Disconnect the serial connection to AMForth

        This is safe to call even if there is currently no connection."""
        if self._serialconn:
            self._serialconn.close()
            self._serialconn = None

    def serial_reconnect(self):
        """Reconnect the serial connection to AMForth

        This is the same as calling serial_connect while there is an
        existing connection.  It is provided to make the clear when
        the intent is to re-establish an existing connection (usually
        to apply new settings) versus creating a new connectoion."""
        self.serial_connect()

    def find_prompt(self):
        "Attempt to find a prompt by sending a newline and verifying echo"
        if not self.serial_connected:
            self.serial_connect()
        # Use a short timeout to quickly detect if can't communicate
        self._serialconn.timeout = 2.0
        try:
            try:
                self.send_line("\n") # Get empty line echo to make sure ready
                self.read_response() # Throw away the response.
            except (serial.SerialException, OSError, AMForthException) as e:
                self.progress_callback("Error", None, str(e))
                raise AMForthException("Failed to get prompt: %s" % str(e))
        finally:
            # Restore the current timeout
            self._serialconn.timeout = self._config.current_behavior.timeout

    amforth_error_re = re.compile(r" \?\? -\d+ \d+\s*$")

    def _argument_path(self, filename):
        """Resolve a command-line or directive path against the AmForth root."""
        if filename.startswith("~/"):
            return os.path.abspath(os.path.join(self._amforth_root, filename[2:]))
        if not os.path.dirname(filename):
            return self.resolve_file_path(filename)
        return os.path.abspath(filename)

    def _resolve_word_target(self, filename):
        """Resolve a source target to an assembly file under a words directory."""
        if filename.startswith("~/"):
            path = os.path.abspath(os.path.join(self._amforth_root, filename[2:]))
        elif os.path.dirname(filename):
            path = os.path.abspath(filename)
        else:
            path = None
        if path is not None:
            if not os.path.isfile(path) or os.path.basename(os.path.dirname(path)) != "words":
                raise AMForthException("Target file must be in a words directory: " + path)
            return path

        matches = self._word_files.get(filename, [])
        if not matches:
            raise AMForthException("Target file " + filename + " not found in a words directory")
        if len(matches) == 1:
            return matches[0]

        return self._select_indexed_path("target files matching " + filename, matches)

    def _select_indexed_path(self, description, matches):
        """Prompt for a choice when a filename has multiple matches."""
        print("Multiple " + description + ":")
        for index, match in enumerate(matches, 1):
            print(f"  {index}: ~/{os.path.relpath(match, self._amforth_root)}")
        while True:
            try:
                choice = input(f"Select file [1-{len(matches)}]: ").strip()
            except (EOFError, KeyboardInterrupt):
                raise AMForthException("File selection cancelled")
            try:
                selected = int(choice)
            except ValueError:
                selected = 0
            if 1 <= selected <= len(matches):
                return matches[selected - 1]
            print(f"Enter a number from 1 to {len(matches)}")

    def _source_from_target(self, target_path):
        """Read and validate the original source path recorded in an assembly target."""
        provenance_re = re.compile(
            r"^\s*#\s*transpiling\s+(.+?)\s+on\s+\d{4}/\d{2}/\d{2}\s+\d{2}:\d{2}:\d{2}\s*$"
        )
        try:
            with open(target_path, "r", encoding=self._encoding) as target:
                for line in target:
                    match = provenance_re.match(line)
                    if match:
                        relative_source = match.group(1)
                        if os.path.isabs(relative_source):
                            raise AMForthException("Provenance source path must be relative to the AmForth root")
                        source_path = os.path.abspath(os.path.join(self._amforth_root, relative_source))
                        if os.path.isfile(source_path):
                            return source_path
                        raise AMForthException("Provenance source file not found: " + source_path)
        except OSError as e:
            raise AMForthException("Unable to read target file " + target_path + ": " + str(e))
        raise AMForthException("No valid transpiling provenance header in " + target_path)

    def transpile_source(self, source_path, display_name=None):
        """Transpile a resolved Forth source file and return formatted ITC assembly."""
        if not self._xt_addresses:
            self._load_symbols()
        if not self._xt_addresses:
            raise AMForthException("No XT symbols loaded from " + str(self._sym_file))
        self.find_prompt()
        if self._amforth_cpu == "":
            self._update_cpu()
        self.send_line("+tpile\n")
        response = self.read_response()
        if self.amforth_error_re.search(response):
            msg = "transpiling not supported by target"
            self.progress_callback("Error", None, msg)
            raise AMForthException(msg)
        self._transpiling = True
        self._transpiled_lines = []
        try:
            self.upload_file(display_name or source_path, True, source_path)
        finally:
            self._transpiling = False
            self.send_line("-tpile\n")
            self.read_response()
        output = StringIO()
        with redirect_stdout(output):
            self.process_transpiled_lines(self._transpiled_lines, source_path)
        return output.getvalue()

    def transpile_file(self, filename, to=None):
        """Transpile a source or update an assembly target, preserving provenance.

        The method resolves source and target filenames, enables the target-side
        transpiler, uploads the source as a trace-producing operation, and then
        either prints generated assembly or writes it back to the selected
        assembly file. Target transpiler support is detected before output is
        generated.
        """
        if not self._filedirs and not self._word_files:
            self._update_files()
        ext = os.path.splitext(filename)[1]
        source_extensions = (".tpf", ".f", ".frt", ".fr", ".fs", ".fth")
        target_path = None
        if not ext and os.path.basename(filename) == filename:
            stem = filename
            matches = []
            for indexed_name, directories in self._filedirs.items():
                if os.path.splitext(indexed_name)[1] not in source_extensions or os.path.splitext(indexed_name)[0] != stem:
                    continue
                matches.extend(os.path.realpath(os.path.join(directory, indexed_name)) for directory in directories)
            for indexed_name, paths in self._word_files.items():
                if os.path.splitext(indexed_name)[0] == stem:
                    matches.extend(paths)
            matches = sorted(set(matches))
            if not matches:
                raise AMForthException("No source or target file matches " + filename)
            filename = matches[0] if len(matches) == 1 else self._select_indexed_path("source or target files matching " + filename, matches)
            ext = os.path.splitext(filename)[1]

        if ext in source_extensions:
            source_path = self._argument_path(filename)
            if not os.path.isfile(source_path):
                raise AMForthException("Source file not found: " + source_path)
        elif ext in (".s", ".S"):
            target_path = self._resolve_word_target(filename)
            source_path = self._source_from_target(target_path)
        else:
            raise AMForthException("Unsupported #transpile filename extension: " + ext)

        result = self.transpile_source(source_path, display_name=filename)
        if to is not None:
            with open(to, "w", encoding=self._encoding) as out:
                out.write(result)
            self.progress_callback("Information", None, "Wrote " + to)
        elif target_path is None:
            print(result, end="")
        else:
            with open(target_path, "w", encoding=self._encoding) as target:
                target.write(result)
            self.progress_callback("Information", None, f"Updated ~/{os.path.relpath(target_path, self._amforth_root)}")

    def resolve_file_path(self, filename):
        """Resolve a bare filename through the host search path."""
        if os.path.dirname(filename):
            fpath = filename
            self.progress_callback("Information", None, "using " + filename + " verbatim")
        else:
            if filename not in self._filedirs:
                self.progress_callback("Error", None, "file " + filename + " not found in search path")
                raise AMForthException("file " + filename + " not found in search path")
            if len(self._filedirs[filename]) != 1:
                self.progress_callback("Error", None, "Wrong # of file " + filename + " found in search path")
                raise AMForthException("Wrong # of file occurances: " + filename + " (" + str(len(self._filedirs[filename])) + ")\n\t" + "\n\t".join(self._filedirs[filename]))
            self.progress_callback("Information", None, "using " + filename + " from" + self._filedirs[filename][0])
            fpath = os.path.join(self._filedirs[filename][0], filename)
        return fpath

    def upload_file(self, filename, install=False, fpath=None):
        """Upload one Forth file while isolating file-scoped behavior.

        This resolves the file, pushes a copied behavior context for nested
        directives, changes to the file directory, sends each line, and restores
        the caller's context in a finally block. Duplicate require operations
        are skipped unless the file is explicitly installed.
        """
        if not install and filename in self._uploaded:
            return False
        else:
            self._uploaded.add(filename)
        self._update_files()
        if fpath is None:
            fpath = self.resolve_file_path(filename)
        self._config.push_file(fpath)
        fdir=os.path.dirname(fpath)
        print ("**** " + self._config.current_behavior.working_directory)
        if os.path.isabs(fdir):
          dirpath = os.path.normpath(fdir)
        else:
          oldpath = self._config.current_behavior.working_directory
          dirpath = os.path.normpath(os.path.join(oldpath, fdir))
        self._config.current_behavior.working_directory = dirpath

        try:
            try:
                self.find_prompt()
            except AMForthException as e:
                self.progress_callback("Error", None, str(e))
                raise
            if self._amforth_cpu=="":
                self._update_cpu()
                self._update_files()
            self.progress_callback("File", None, fpath)
            try:
                with open(fpath, "r") as f:
                    self._send_file_contents(f)
            except (OSError, IOError) as e:
                self.progress_callback("Error", None, str(e))
                raise AMForthException("Unknown file: " + fpath)
            self._last_error = ()
        finally:
            print ("**** " + self._config.current_behavior.working_directory)
            self._config.pop_file()
            self._serialconn.timeout = self._config.current_behavior.timeout
            try:
                os.chdir(self._config.current_behavior.working_directory)
            except OSError as e:
                errmsg = ("Failed to change to directory '%s': %s"
                          % (self._config.current_behavior.working_directory,
                             str(e)))
                self.progress_callback("Error", None, errmsg)
                raise AMForthException(errmsg)
        # update the included-wl on the controller
        if self._update_uploaded:
           self.send_line("get-current uploaded-wl set-current create " + filename + " set-current")
        return True

    def _send_file_contents(self, f):
        """Process an open file line-by-line and send executable Forth to the target.

        The method advances next-line behavior for each line, handles blank and
        comment text, extracts directives, manages transpiler pass-through
        regions, sends Forth, and validates responses. Output and error policy
        are checked against the behavior active for the current line.
        """
        in_comment = False
        lineno = 0
        comment = []
        pass_through = None
        for full_line in f:
            self._config.advance_line()
            self._serialconn.timeout = self._config.current_behavior.timeout
            try:
                os.chdir(self._config.current_behavior.working_directory)
            except OSError as e:
                errmsg = ("Failed to change to directory '%s': %s"
                          % (self._config.current_behavior.working_directory,
                             str(e)))
                self.progress_callback("Error", None, errmsg)
                raise AMForthException(errmsg)
            lineno += 1
            line_ending = "\n" if full_line.endswith("\n") else ""
            if full_line and full_line[-1] == "\n":
                full_line = full_line[:-1]
            if full_line and full_line[-1] == "\r":
                full_line = full_line[:-1]

            def flush_comment(ending="\n"):
                nonlocal comment
                if comment:
                    comment_lines = [c.lstrip("\\ ").rstrip() for c in comment]
                    comment_output = "\n".join(
                        item if item.startswith("#") else (f"# {item}" if item else "#")
                        for item in comment_lines
                    ) + (ending or "\n")
                    self._transpiled_lines.append((None, comment_output, None))
                    comment = []

            if self._transpiling:
                right_trimmed_line = full_line.rstrip()
                if pass_through is None:
                    # Ignore brace markers in Forth line comments. The standard
                    # preprocessing below handles the actual comment syntax.
                    marker_line = full_line
                    comment_at = marker_line.find("\\")
                    if comment_at >= 0:
                        marker_line = marker_line[:comment_at]
                    opening = re.search(r"\{\{|\{", marker_line)
                    if opening:
                        flush_comment(line_ending)
                        marker = opening.group(0)
                        closing_marker = "}}" if marker == "{{" else "}"
                        close_at = marker_line.find(closing_marker, opening.end())
                        content = marker_line[opening.end():close_at if close_at >= 0 else None].rstrip()
                        if close_at >= 0:
                            if content:
                                content += line_ending
                            else:
                                content = line_ending or "\n"
                            self._transpiled_lines.append((None, textwrap.dedent(content), "passthrough"))
                            # Retain any Forth text outside the pass-through region.
                            full_line = full_line[:opening.start()] + full_line[close_at + len(closing_marker):]
                        else:
                            pass_through = []
                            if content:
                                pass_through.append(content + line_ending)
                            else:
                                pass_through.append(line_ending or "\n")
                            full_line = full_line[:opening.start()]
                            if not full_line.strip():
                                continue
                        if not full_line.strip():
                            continue
                else:
                    closing_match = re.search(r"\}\}|\}", right_trimmed_line)
                    if closing_match:
                        content = right_trimmed_line[:closing_match.start()].rstrip()
                        if content:
                            pass_through.append(content + line_ending)
                        else:
                            pass_through.append(line_ending or "\n")
                        content = textwrap.dedent("".join(pass_through))
                        self._transpiled_lines.append((None, content, "passthrough"))
                        pass_through = None
                        full_line = full_line[closing_match.end():]
                        if not full_line.strip():
                            continue
                    else:
                        pass_through.append(right_trimmed_line + line_ending)
                    continue

            line = full_line.strip()
            if len(line) == 0:
                if in_comment:
                    self.progress_callback("Comment", lineno, full_line)
                    if self._transpiling:
                        comment.append(line)
                else:
                    self.progress_callback("Whitespace", lineno, full_line)
                    if self._transpiling:
                        flush_comment(line_ending)
                        self._transpiled_lines.append((None, line_ending or "\n", "source-blank"))
                continue
            try:
                (line, in_comment,
                 directive,
                 directive_arg) = self.preprocess_line(full_line, in_comment,
                                                       self.upload_directives)
            except AMForthException as e:
                self._record_error(lineno)
                self.progress_callback("Error", lineno, full_line)
                self.progress_callback("Error", None, str(e))
                raise
            if directive:
                self.progress_callback("Directive", lineno, full_line)
                if directive == "#exit":
                    break
                elif directive == "#interact":
                    self.interact()
                    continue
                self.handle_common_directives(directive, directive_arg)
                continue
            if len(line) == 0:
                self.progress_callback("Comment", lineno, full_line)
                if self._transpiling:
                        comment.append(full_line.strip())
                continue
            try:
                self.send_line(line)
            except AMForthException as e:
                self._record_error(lineno)
                self.progress_callback("Error", lineno, full_line)
                self.progress_callback("Error", None, str(e))
                raise
            response = self.read_response()
            self.progress_callback("Sent", lineno, full_line)
            if response[-3:] == " ok":
                if len(response) > 3:
                    for l in StringIO(response[:-3]):
                        self.progress_callback("Output", lineno, l.rstrip())
                    r = self._config.current_behavior.expected_output_regexp
                    if r:
                        m = re.match(r, response[:-3], re.MULTILINE)
                        response_ok = m is not None
                    else:
                        response_ok = False
                    if not response_ok:
                        if self._config.current_behavior.error_on_output:
                            errmsg = "Unexpected output after line."
                            errmsg += " To allow, specify --no-error-on-output."
                            self.progress_callback("Error", lineno, errmsg)
                            if not self._config.current_behavior.ignore_errors:
                                self._record_error(lineno)
                                raise AMForthException(errmsg)
                elif self._log:
                    self._log.write(line + "\n")
                if self._transpiling: 
                    self._transpiled_lines.append((full_line, response[:-3], comment))
                    comment = []
            else:
                self.progress_callback("Error", None, response)
                if not self._config.current_behavior.ignore_errors:
                    self._record_error(lineno)
                    raise AMForthException("Error in line sent")
        if pass_through is not None:
            raise AMForthException("Unclosed pass-through block at end of file")

    def preprocess_line(self, line, in_delim_comment=False, directives=[]):
        """Normalize source text and extract an optional shell directive.

        This removes comments and whitespace that need not reach the target,
        preserves strings and character literals, applies application/register
        substitutions and standard lowercase names, and recognizes directives
        only in uncommented or commented positions allowed by current behavior.
        It also carries parenthesized-comment state across physical lines.
        """
        # Compresses whitespace, including comments so send minimum
        # data to atmega
        result =  []
        comment_words = []
        char_quote = False
        in_string = False
        in_line_comment = False
        directive = None
        directive_arg = []
        words = self._split_space_or_tab(line)
        for iw,w in enumerate(words):
            if in_string:
                try:
                    i = w.index('"')
                except ValueError:
                    result[-1] += " " + w
                    continue
                in_string = False
                result[-1] += " " + w[:i+1]
                result[-1] = result[-1][1:]  # remove extra initial space
                w = w[i+1:]

            if in_delim_comment:
                try:
                    i = w.index(")")
                except ValueError:
                    pass
                else:
                    in_delim_comment = False
                    w = w[i+1:]

            if not w:
                continue
            if w in self._appl_defs:
                w = self._appl_defs[w]
            elif w in self._amforth_regs:
                w = self._amforth_regs[w]
            elif w.upper() in self.stdwords:
                w = w.lower()
            if char_quote:
                result.append(w)
                char_quote = False
                continue

            if w == "(":
                if not in_delim_comment:
                    in_delim_comment = True
                else:
                    raise AMForthException("Illegal nested comment")
                continue

            if not in_delim_comment and not in_line_comment:
                if w == "\\" and (iw == 0 or words[iw-1].lower() != "postpone"):
                    in_line_comment = True
                    continue

                elif w in self._config.current_behavior.start_string_words:
                    in_string = True
                    result.append(w)
                    result.append('')
                    continue

                if w in self._config.current_behavior.quote_char_words:
                    char_quote = True  # no continue deliberately

                if directive:
                    directive_arg.append(w)
                else:
                    if (self._config.current_behavior.directive_uncommented
                        and not result
                        and w in directives):
                        directive = w
                    else:
                        result.append(w)
            else:
                if directive:
                    directive_arg.append(w)
                else:
                    if (self._config.current_behavior.directive_commented
                        and not result
                        and not comment_words
                        and w in directives):
                        directive = w
                    else:
                        comment_words.append(w)

        if directive and len(result):
            raise AMForthError("Directive must not have other content: %s",
                               " ".join(result))

        return (" ".join(result), in_delim_comment,
                directive, " ".join(directive_arg))

    def _record_error(self, lineno):
        """Record the current file and line as the latest editable error."""
        fn = self._config.current_behavior.filename
        if fn:
            self._last_error = (fn, lineno)

    def _split_space_or_tab(self, line):
        """Split a line on spaces and tabs while preserving empty separators."""
        result = [""]
        for c in line:
            if c == " " or c == "\t":
                result.append("")
            else:
                result[-1] += c
        return result

    def handle_common_directives(self, directive, directive_arg):
        """Execute directives shared by file uploads and interactive input.

        The implementation dispatches include/require and working-directory
        operations, plus timeout, error, output, word-preprocessing, and directive
        configuration overrides. Some overrides change the current file while
        "-next" variants copy the current behavior for exactly the next line.
        """
        if directive == "#include" or directive == "#require":
            fn = directive_arg.strip()
            fn = fn.strip('"')
            if self.upload_file(fn, directive == "#include"):
                resume_fn = self._config.current_behavior.filename
                if resume_fn:
                    self.progress_callback("File", None, resume_fn + " (resumed)")
            else:
                self.progress_callback("Information", None, "already uploaded")
        elif directive == "#cd":
            dirname = directive_arg.strip()
            if os.path.isabs(dirname):
                dirpath = os.path.normpath(dirname)
            else:
                oldpath = self._config.current_behavior.working_directory
                dirpath = os.path.normpath(os.path.join(oldpath, dirname))
            self._config.current_behavior.working_directory = dirpath
        elif directive == "#timeout":
            try:
                timeout = float(directive_arg)
            except ValueError as e:
                self.progress_callback("Error", None, "Invalid timeout")
                return
            self._config.current_file_behavior.timeout = timeout
        elif directive == "#timeout-next":
            try:
                timeout = float(directive_arg)
            except ValueError as e:
                self.progress_callback("Error", None, "Invalid timeout")
                return
            behavior = copy.deepcopy(self._config.current_behavior)
            behavior.timeout = timeout
            self._config.next_line_behavior = behavior
        elif directive == "#ignore-error":
            v = self._yes_or_no_arg(directive_arg)
            self._config.current_file_behavior.ignore_errors = v
        elif directive == "#ignore-error-next":
            v = self._yes_or_no_arg(directive_arg)
            behavior = copy.deepcopy(self._config.current_behavior)
            behavior.ignore_errors = v
            self._config.next_line_behavior = behavior
        elif directive == "#error-on-output":
            v = self._yes_or_no_arg(directive_arg)
            behavior = self._config.current_file_behavior
            behavior.error_on_output = v
        elif directive == "#expect-output-next":
            regexp = directive_arg.strip()
            if not regexp:
                regexp = ".*"
            behavior = copy.deepcopy(self._config.current_behavior)
            behavior.expected_output_regexp = regexp
            self._config.next_line_behavior = behavior
        elif directive == "#start-string-word":
            behavior = self._config.current_file_behavior
            behavior.start_string_words.append(directive_arg.strip().split(" "))
        elif directive == "#quote-char-word":
            behavior = self._config.current_file_behavior
            behavior.quote_char_words.append(directive_arg.strip().split(" "))
        elif directive == "#directive":
            behavior = self._config.current_file_behavior
            behavior.directive_config = directive_arg.strip()
        else:
            errmsg = "Unknown directive: %s %s" % (directive, directive_arg)
            raise AMForthException(errmsg)

    def _yes_or_no_arg(self, directive_arg):
        """Parse an optional yes/no directive argument, defaulting to yes."""
        if not directive_arg:
            return True
        else:
            if directive_arg.lower() == "yes":
                return True
            elif directive_arg.lower() == "no":
                return False
            else:
                errmsg = "Invalid directive argument.  Must be yes or no."
                raise AMForthException(errmsg)

    def send_line(self, line):
        """Write a line to the target and verify that each character is echoed."""
        if len(line) > self.max_line_length - 1: # For newline
            raise AMForthException("Input line > %d char"
                                   % self.max_line_length)
        if "empty.ram" in line.lower().split():
            self._tp_session = {} # those words are gone from the target
        if self.debug:
            sys.stderr.write("|a(     )" + repr(line)[1:-1] + "\n")
            sys.stderr.write("|s(     )")
        for c in line + "\n":
            if self.debug:
                sys.stderr.write(repr(c)[1:-1]+"->")
                sys.stderr.flush()
            self._serialconn.write(c.encode(self._encoding))
            self._serialconn.flush()
            r = self._serialconn.read(1) # Read echo of character we just sent
            r=r.decode(self._encoding)
            while r and (r != c or (c == '\t' and r != ' ')):
                if self.debug:
                    sys.stderr.write(repr(r)[1:-1])
                    sys.stderr.flush()
                r = self._serialconn.read(1).decode(self._encoding)
            if not r:
                raise AMForthException("Input character not echoed.")
            if self.debug:
                sys.stderr.write(repr(r)[1:-1] + "|")
                sys.stderr.flush()
        if self.debug:
            sys.stderr.write("\n")

    _debugger_itc_re = re.compile(
        r"\|D ([0-9A-F]{8}) ([0-9A-F]{8})(?:\s+(?!<<\(IP\)<<)(\S+))?(\s+<<\(IP\)<<)?\s*$"
    )
    def _format_debugger_itc_line(self, match):
        addr = match.group(1)
        xt = match.group(2)
        word = match.group(3)
        pointer = match.group(4)
        if not word:
            word = self._translate_address(xt)
        line = f"{addr} {xt}"
        if word:
            line += f" {word}"
        if pointer:
            line += pointer
        return line

    def read_response_interactive(self):
        """Read one response and format interactive debugger and symbol records.

        Normal responses are returned unchanged. Debugger responses are parsed
        into data-stack, return-stack, instruction-pointer, and ITC frames,
        with numeric addresses translated through the loaded symbol tables.
        The debugger-active state is updated from the response type.
        """
        response = self.read_response()
        # handle debugger info lines
        if response.startswith("|D "):
            self._in_debugger = response.endswith(" ok")
            lines = response.splitlines()
            is_frame = (
                len(lines) >= 2
                and lines[0].startswith("|D DS: ")
                and lines[1].startswith("|D RS: ")
            )
            formatted = []
            if is_frame:
                for line in lines:
                    if line.startswith("|D DS: "):
                        ps = line[7:].strip().split()
                        formatted.append("DS("+ps[0]+"): "+" ".join(ps[1:11])+(" ... " if len(ps) > 11 else ""))
                        continue
                    if line.startswith("|D RS: "):
                        rs = line[7:].strip().split()
                        rs = self._translate_addresses(rs)
                        formatted.append("RS("+repr(len(rs))+"): "+" ".join(rs[:10])+(" ..." if len(rs) > 10 else ""))
                        continue
                    match = self._debugger_itc_re.match(line)
                    if match:
                        formatted.append(self._format_debugger_itc_line(match))
                        continue
                    if line.startswith("|D "):
                        formatted.append(line[3:])
                        continue
            else:
                # Eval output (single-line, multi-line, or error unwind):
                # strip the single leading '|D ' emitted before (evaluate) and
                # preserve all continuation lines.
                if lines:
                    lines[0] = lines[0][3:]
                for line in lines:
                    match = self._debugger_itc_re.match(line)
                    if match:
                        formatted.append(self._format_debugger_itc_line(match))
                    else:
                        formatted.append(line)
            response = "\n".join(formatted)
        else:
            self._in_debugger = False
        return response

    def read_response(self):
        """Read one target response until an error or success terminator."""
        if self.debug:
            sys.stderr.write("|r(     )")
        response = ""
        r = self._serialconn.read(1).decode(self._encoding)
        while r != "":
            if self.debug:
                sys.stderr.write(repr(r)[1:-1])
                sys.stderr.flush()
            response = response + r
            if response[-3:] == " ok":
                # Interactive prompt read and discarded while handling
                # echo of next line sent.
                break
            elif self.amforth_error_cre.search(response) is not None:
                response = response[:-3]  # Don't return prompt in response
                break
            r = self._serialconn.read(1).decode(self._encoding)
        if not response:
            response = "Timed out waiting for ok response"

        if self.debug:
            sys.stderr.write("\n")
        # Strip PROMPTINPUT if present (at the start of the line)
        if response[:2] == "\r\n":
            response = response[2:] 
        return response

    _symbol_table_re = re.compile(r"^0x([0-9a-f]{8}).*\s+(\S+)\s+(\S+)\s+(\S+)$")
    def _load_symbols(self):
        """Load XT, RAM-area, and variable addresses from the symbol table.

        Symbols are sorted into separate arrays for binary lookup. Loading occurs
        only once, and read or format errors clear the loaded XT cache and are
        reported through the progress callback without stopping the shell.
        """
        if len(self._xt_addresses) > 0:
            return
        try:
            with open(self._sym_file) as f:
                for line in f:
                    match = self._symbol_table_re.match(line.strip())
                    if not match:
                        continue

                    addr_str = match.group(1)
                    section = match.group(2)
                    name = match.group(4)
                    if section == "*ABS*":
                        continue
                    if name.startswith("XT_"):
                        addr = int(addr_str, 16)
                        self._xt_addresses.append(addr)
                        self._xt_symbols.append(name)
                        continue
                    if name.startswith("RAM_"):
                        addr = int(addr_str, 16)
                        self._ram_area_addrs.append(addr)
                        self._ram_area_symbols.append(name)
                        continue
                    if name.endswith("_ram"):
                        addr = int(addr_str, 16)
                        if len(self._var_addrs) == 0 or self._var_addrs[-1] < addr:
                            self._var_addrs.append(addr)
                            self._var_symbols.append(name)

        except Exception as e:
            self.progress_callback("Error", None, f"{e}: reading symbol file {self._sym_file}")
            self._xt_addresses = []
            self._xt_symbols = []

        self.progress_callback("Information", None, f"loaded {len(self._xt_addresses)} XT, {len(self._ram_area_addrs)} RAM, {len(self._var_addrs)} VAR symbols")

    def _translate_addresses(self, addrs):
        """ Translate numeric return stack addresses using the loaded symbols (if possible)
        """
        out = []
        for a in addrs:
            ta = self._translate_address(a)
            out.append(ta if ta else a)
        return out

    _address_re = re.compile(r"^([0-9A-F]+)(\+[0-9]+)?$")
    def _translate_address(self, addr):
        """Translate a numeric debugger address to the nearest known symbol.

        XT and variable/value/defer addresses use exact-symbol lookup, while
        RAM areas use relative offsets. The optional address suffix is retained
        for exact-symbol matches.
        """
        match = self._address_re.match(addr)
        if not match:
            return None
        addr = match.group(1)
        suffix = match.group(2)
        val = int(addr,16)
        # check XT symbol match
        i = bisect.bisect(self._xt_addresses, val)
        if 0 < i <= len(self._xt_addresses):
            diff = val - self._xt_addresses[i-1]
            if diff == 0:
                name = self._xt_symbols[i-1]
                return (name+suffix if suffix else name)
        # Check exact variable/value/defer RAM address match before RAM area ranges
        i = bisect.bisect(self._var_addrs, val)
        if 0 < i <= len(self._var_addrs):
            diff = val - self._var_addrs[i-1]
            if diff == 0:
                name = self._var_symbols[i-1]
                return (name+suffix if suffix else name)
        # check RAM area match
        i = bisect.bisect(self._ram_area_addrs, val)
        if 0 < i < len(self._ram_area_addrs):
            name = self._ram_area_symbols[i-1]
            # show stack area addresses as negative offsets from upper bound
            if name.endswith("stack"):
                name = self._ram_area_symbols[i]
                diff = val - self._ram_area_addrs[i]
            else:
                diff = val - self._ram_area_addrs[i-1]
            if diff == 0:
                return name
            else:
                offset = repr(diff) if diff < 0 else "+"+repr(diff)
                return name+offset
        elif i == len(self._ram_area_addrs) and i > 0 and val == self._ram_area_addrs[i-1]:
            return self._ram_area_symbols[i-1]
        return None

    _word_comment_re = re.compile(r"(\(.*--.*\))\s*\\{1,2}#?\s*(.*)$")
    _word_comment_hash_re = re.compile(r"\\{1,2}#\s*(\(.*--.*\))\s*(.*)$")
    _word_sig_only_re = re.compile(r"(?:^|\s)((?:\([^)]*--[^)]*\))+)")

    @staticmethod
    def _collapse_adjacent_labels(lines):
        """Merge adjacent label tokens and rewrite branch references per word.

        It groups trace tokens belonging to one word definition, detects adjacent label
        sequences, aliases each later adjacent label to the first label, removes
        redundant labels, and rewrites forward/backward label references.
        Finalization occurs at word boundaries and at the end of each word.
        """
        result = list(lines)
        word_entries = []
        aliases = {}
        previous_label = None

        def finish_word():
            if not word_entries:
                return

            def canonical(label):
                while label in aliases:
                    label = aliases[label]
                return label

            for line_index, tokens in word_entries:
                rewritten = []
                for token in tokens:
                    if token[0] == 'L' and token[1:] in aliases:
                        continue
                    if token[0] in ('F', 'B') and token[1:] in aliases:
                        token = token[0] + canonical(token[1:])
                    rewritten.append(token)
                line, _, comment = result[line_index]
                result[line_index] = (line, " ".join(rewritten), comment)

        for index, (line, response, comment) in enumerate(result):
            if line is None or not response:
                continue
            tokens = response.split()
            if tokens and tokens[0][0] == 'W':
                finish_word()
                word_entries = []
                aliases = {}
                previous_label = None

            if word_entries or (tokens and tokens[0][0] == 'W'):
                word_entries.append((index, tokens))
                for token in tokens:
                    if token[0] == 'L':
                        if previous_label is not None:
                            aliases[token[1:]] = previous_label
                        else:
                            previous_label = token[1:]
                    else:
                        previous_label = None
                if any(token[0] == 'E' for token in tokens):
                    finish_word()
                    word_entries = []
                    aliases = {}
                    previous_label = None

        finish_word()
        return result

    @staticmethod
    def _apply_immediate(lines, encoding="ascii"):
        """Promote the preceding colon word to immediate when an IMMED token appears.

        Standard Forth `immediate` runs after `;` (on the same or a later line)
        and emits an `IMMED` token.  This pre-pass rewrites the preceding word's
        `WW`/`Ww` token to `WI`/`Wi` (idempotent on `WI`/`Wi`) and strips `IMMED`.
        """
        result = list(lines)
        last_word_index = None
        last_word_tokens = None

        for index, (line, response, comment) in enumerate(result):
            if line is None or not response:
                continue
            tokens = response.split()
            if tokens and tokens[0][0] == 'W':
                last_word_index = index
                last_word_tokens = tokens
            if "IMMED" in tokens:
                if last_word_index is None:
                    raise AMForthException("immediate has no preceding word definition")
                w_tok = last_word_tokens[0]
                w_type = w_tok[1]
                if w_type not in ('W', 'w', 'I', 'i'):
                    name = bytes.fromhex(w_tok[2:]).decode(encoding, errors="replace")
                    raise AMForthException(
                        f'immediate only applies to colon definitions, not word "{name}"'
                    )
                if w_type == 'W':
                    last_word_tokens[0] = 'WI' + w_tok[2:]
                elif w_type == 'w':
                    last_word_tokens[0] = 'Wi' + w_tok[2:]
                w_line, _, w_comment = result[last_word_index]
                result[last_word_index] = (w_line, " ".join(last_word_tokens), w_comment)
                tokens = [t for t in tokens if t != "IMMED"]
                if last_word_index == index:
                    last_word_tokens = tokens
                result[index] = (line, " ".join(tokens), comment)

        return result

    @staticmethod
    def _close_open_data(lines):
        """Auto-close DATA/NODATA words that omit an explicit `tpile.end`.

        Inserts a synthetic `(None, "", "auto-end")` marker immediately after
        the last line belonging to an unclosed `WD`/`Wd` definition before the
        next word definition or EOF.  Contiguous pass-through blocks (no
        preceding blank line) stay inside the DATA word; blank-line-separated
        top-level pass-through blocks and comments fall outside `END`.
        """
        result = []
        data_open = False
        last_data_pos = None
        saw_blank = False

        def close_data():
            nonlocal data_open, last_data_pos, saw_blank
            if data_open and last_data_pos is not None:
                result.insert(last_data_pos + 1, (None, "", "auto-end"))
            data_open = False
            last_data_pos = None
            saw_blank = False

        for entry in lines:
            line, response, comment = entry
            if line is None:
                if comment == "source-blank":
                    if data_open:
                        saw_blank = True
                elif comment == "passthrough" and data_open and not saw_blank:
                    last_data_pos = len(result)
                result.append(entry)
                continue
            tokens = response.split() if response else []
            if tokens and tokens[0][0] == 'W':
                close_data()
                if tokens[0][1] in ('D', 'd') and 'END' not in tokens:
                    data_open = True
                    last_data_pos = len(result)
                    saw_blank = False
                result.append(entry)
                continue
            if data_open:
                if 'END' in tokens:
                    data_open = False
                    last_data_pos = None
                    saw_blank = False
                else:
                    last_data_pos = len(result)
                    saw_blank = False
            result.append(entry)

        close_data()
        return result

    def process_transpiled_lines(self, lines, filename):
        """Convert target transpiler traces into formatted ITC assembly source.
        """
        orig_xt_addresses = self._xt_addresses
        orig_xt_symbols = self._xt_symbols
        self._xt_addresses = list(orig_xt_addresses)
        self._xt_symbols = list(orig_xt_symbols)
        # words transpiled earlier in this session (still on the target) are named too
        for addr, name in self._tp_session.items():
            self._set_xt_symbol(addr, name)
        try:
            self._process_transpiled_lines(lines, filename)
        finally:
            base = dict(zip(orig_xt_addresses, orig_xt_symbols))
            self._tp_session = {a: n for a, n in zip(self._xt_addresses, self._xt_symbols)
                                if base.get(a) != n}
            self._xt_addresses = orig_xt_addresses
            self._xt_symbols = orig_xt_symbols

    def _set_xt_symbol(self, addr, name):
        """Name XT address addr in the (sorted) XT symbol table."""
        idx = bisect.bisect_left(self._xt_addresses, addr)
        if idx < len(self._xt_addresses) and self._xt_addresses[idx] == addr:
            self._xt_symbols[idx] = name
        else:
            self._xt_addresses.insert(idx, addr)
            self._xt_symbols.insert(idx, name)

    def _process_transpiled_lines(self, lines, filename):
        lines = self._apply_immediate(lines, self._encoding)
        lines = self._close_open_data(lines)
        lines = self._collapse_adjacent_labels(lines)
        source_path = os.path.relpath(filename, self._amforth_root)
        print(f"# transpiling {source_path} on {datetime.now():%Y/%m/%d %H:%M:%S}\n")
        xt_dosliteral = self._xt_addresses[self._xt_symbols.index("XT_DOSLITERAL")]
        xt_doliteral = self._xt_addresses[self._xt_symbols.index("XT_DOLITERAL")]
        xt_execute = self._xt_addresses[self._xt_symbols.index("XT_EXECUTE")]
        labels = {}
        output_line_open = False
        output_line_prefix_len = 0
        last_output_was_label = False
        in_word = False
        for line, response, comment in lines:
            if line is None:
                if comment == "auto-end":
                    if output_line_open:
                        print()
                    print(f"END {symbol}")
                    output_line_open = False
                    output_line_prefix_len = 0
                    separator = ""
                    current_directive = None
                    labels = {}
                    last_output_was_label = False
                    in_word = False
                    continue
                if comment == "source-blank" and last_output_was_label:
                    last_output_was_label = False
                    continue
                if output_line_open and comment != "source-blank":
                    print()
                    output_line_open = False
                    output_line_prefix_len = 0
                print(response, end="")
                if response:
                    output_line_open = not response.endswith("\n")
                    output_line_prefix_len = 0
                    if comment != "source-blank":
                        last_output_was_label = False
                continue
            # offset is the line offset to use for ouput
            # it is dictated by the formatting of the source file
            offset = len(line) - len(line.lstrip())
            if in_word:
                offset = max(offset, 4)
            line = line.strip()
            tokens = response.split()
            # assuming that any word definition always starts on its own line
            if len(tokens) > 0 and tokens[0][0] == 'W':
                # starting a new word
                in_word = True
                print("# " + '='*max(len(line), 80)) 
                print(f"# {line}")
                print("# " + '='*max(len(line), 80)) 
                output_line_open = False
                output_line_prefix_len = 0
                last_output_was_label = False
                token = tokens[0]
                type = token[1]
                name = bytes.fromhex(token[2:]).decode(self._encoding)
                gas_name = _gas_escape(name)
                is_nvariable = (
                    type in ('V', 'v')
                    and len(tokens) > 3
                    and tokens[3][0] in ('#', '^')
                )
                is_colonalias = (
                    type == 'A'
                    and len(tokens) > 3
                    and tokens[3][0] == 'X'
                )
                match type:
                    case 'W':
                        print(f'COLON "{gas_name}"', end="")
                    case 'w':
                        print(f'NOCOLON "{gas_name}"', end="")
                    case 'I':
                        print(f'IMMED "{gas_name}"', end="")
                    case 'i':
                        print(f'NOIMMED "{gas_name}"', end="")
                    case 'V':
                        macro = 'NVARIABLE' if is_nvariable else 'VARIABLE'
                        print(f'{macro} "{gas_name}"', end="")
                    case 'v':
                        macro = 'NONVAR' if is_nvariable else 'NOVAR'
                        print(f'{macro} "{gas_name}"', end="")
                    case 'C':
                        print(f'CONSTANT "{gas_name}"', end="")
                    case 'c':
                        print(f'NOCON "{gas_name}"', end="")
                    case 'U':
                        print(f'UVAR "{gas_name}"', end="")
                    case 'L':
                        print(f'VALUE "{gas_name}"', end="")
                    case 'l':
                        print(f'NOVAL "{gas_name}"', end="")
                    case 'F':
                        print(f'DEFER "{gas_name}"', end="")
                    case 'D':
                        print(f'DATA "{gas_name}"', end="")
                    case 'd':
                        print(f'NODATA "{gas_name}"', end="")
                    case 'A':
                        macro = 'COLONALIAS' if is_colonalias else 'CODEALIAS'
                        print(f'{macro} "{gas_name}"', end="")
                    case _:
                        msg = f'Unrecognized word type {type}, word "{name}"'
                        self.progress_callback("Error", None,  msg)
                        raise AMForthException(msg)
                symbol = nameToSymbol(name)
                if not symbol:
                    msg = f'invalid character in word name "{name}", check _symbolCharTable'
                    self.progress_callback("Error", None,  msg)
                    raise AMForthException(msg)
                print(f", {symbol}", end="")
                # XT of the current word follows (from LATEST)
                addr = int(tokens[1][1:], 16)
                self._set_xt_symbol(addr, f"XT_{symbol}")
                if type == 'W' or type == 'I' or type == 'D':
                    # drop the word XT
                    tokens = tokens[3:]
                elif type in ('C', 'c', 'L', 'l'):
                    # add the value to the definition
                    val = tokens[3]
                    val = val[1:] if val[0] == '^' else f'0x{val[1:]}'
                    print(f', {val}', end="")
                    tokens = tokens[4:]
                elif is_nvariable:
                    # add the cell count (decimal for numeric literals, or symbol name)
                    val = tokens[3]
                    size = val[1:] if val[0] == '^' else str(int(val[1:], 16))
                    print(f', {size}', end="")
                    tokens = tokens[4:]
                elif type == 'U':
                    # add the user index (decimal; UVAR range-checks it)
                    print(f', {int(tokens[3][1:], 16)}', end="")
                    tokens = tokens[4:]
                elif type == 'F':
                    # xdefer gives a default action: an XT token (an earlier
                    # word) or a symbol token (<<$ XT_FOO xdefer name).
                    # defer gives none and starts unbound (0), matching
                    # core/words/defer.s
                    val = tokens[3] if len(tokens) > 3 else ""
                    if val[:1] == 'X':
                        if int(val[1:], 16) == 0:
                            xt = "0"
                        else:
                            xt = self._translate_address(val[1:])
                            if not xt or not xt.startswith("XT_"):
                                msg = f'DEFER "{name}": default {val[1:]} is not a known word'
                                self.progress_callback("Error", None, msg)
                                raise AMForthException(msg)
                        print(f', {xt}', end="")
                        tokens = tokens[4:]
                    elif val[:1] == '^':
                        print(f', {val[1:]}', end="")
                        tokens = tokens[4:]
                    else:
                        print(', 0', end="")
                        tokens = tokens[3:]
                elif type == 'A':
                    # synonym / alias: CODEALIAS emits WA<name> X<new> X<target> END;
                    # COLONALIAS emits WA<name> X<new> X<DOALIAS> X<target> END.
                    val = tokens[3] if is_colonalias else (tokens[2] if len(tokens) > 2 else "")
                    if val[:1] != 'X':
                        msg = f'{macro} "{name}": missing target XT'
                        self.progress_callback("Error", None, msg)
                        raise AMForthException(msg)
                    xt = self._translate_address(val[1:])
                    if not xt or not xt.startswith("XT_"):
                        msg = f'{macro} "{name}": target {val[1:]} is not a known word'
                        self.progress_callback("Error", None, msg)
                        raise AMForthException(msg)
                    print(f', {xt[3:]}', end="")
                    tokens = tokens[4:] if is_colonalias else tokens[3:]
                else:
                    # drop the XT value
                    tokens = tokens[3:]
                sig = (self._word_comment_re.search(line)
                       or self._word_comment_hash_re.search(line)
                       or self._word_sig_only_re.search(line))
                if sig:
                    sig_desc = sig.group(2).rstrip() if sig.lastindex >= 2 else ""
                    if sig_desc:
                        print(f" /* {sig.group(1)} {sig_desc} */")
                    else:
                        print(f" /* {sig.group(1)} */")
                else:
                    print()
                if len(comment) > 0:
                    description = [l.lstrip("\\ ").rstrip() for l in comment]
                    # A preceding Forth block comment is the long word
                    # description; emit its contents without the Forth
                    # comment delimiters. Inline comments on the definition
                    # line are handled separately above.
                    if description[0].startswith("(") and description[-1].endswith(")"):
                        description[0] = description[0][1:].lstrip()
                        description[-1] = description[-1][:-1].rstrip()
                        if not description[-1]:
                            description.pop()
                        if description and not description[0]:
                            description.pop(0)
                    body = "\n".join(f"   {d}" if d else "" for d in description)
                    print(f"/*\n{body}\n*/")
                    output_line_open = False
            else:
                comment_offset = offset
                if output_line_open:
                    comment_offset = max(1, offset - output_line_prefix_len)
                if len(comment) > 0:
                    for idx, c in enumerate(comment):
                        pad = " " * (comment_offset if idx == 0 else offset)
                        c = c.rstrip()
                        print(f"{pad}# {c}" if c else f"{pad}#")
                    comment_offset = offset
                print(" " * comment_offset + "# " + line)
                output_line_open = False
                output_line_prefix_len = 0
                last_output_was_label = False
            separator = " " * offset
            current_directive = None
            skip_next = False
            for i, token in enumerate(tokens):
                if skip_next:
                    skip_next = False
                    continue
                is_string_literal = (
                    # when processing DOSLITERAL before string token
                    token[0] == 'X'
                    and int(token[1:], 16) == xt_dosliteral
                    and i + 1 < len(tokens)
                    and tokens[i+1][0] == 'S'
                )
                is_symbol_execute = (
                    # when processing the DOLITERAL before the symbol token
                    token[0] == 'X'
                    and int(token[1:], 16) == xt_doliteral
                    and i + 2 < len(tokens)
                    and tokens[i+1][0] == '^'
                    and tokens[i+2][0] == 'X'
                    and int(tokens[i+2][1:], 16) == xt_execute
                ) or (
                    # when processing the symbol token
                    token[0] == '^'
                    and i + 1 < len(tokens)
                    and tokens[i+1][0] == 'X'
                    and int(tokens[i+1][1:], 16) == xt_execute
                )
                emits_data = ( # means the token emits .word or .byte
                    token[0] in ('X', '#', '$', '^', '`', 'F', 'B')
                    and not is_string_literal
                    and token != "X00000000"
                    and not (token[0] == 'X' and is_symbol_execute)
                )
                if emits_data:
                    directive = ".byte" if token[0] in ('$', '`') else ".word"
                    if directive != current_directive:
                        if current_directive is not None and output_line_open:
                            print()
                            output_line_open = False
                            output_line_prefix_len = 0
                        prefix = separator if current_directive is None else " " * offset
                        print(prefix + directive + " ", end="")
                        current_directive = directive
                    else:
                        print(separator, end="")
                    output_line_open = True
                match token[0]:
                    case 'X':
                        # >mark compiles XT 0 to create space for >resolve to write the address to, skip it
                        # also skip DOSLITERAL if it's followed by string token (the STRING macro includes it)
                        # or DOLITERAL if followed by symbol token and XT_EXECUTE
                        if token == "X00000000" or is_string_literal or is_symbol_execute:
                            pass
                        else:
                            xt = self._translate_address(token[1:])
                            print(f"{xt}", end="")
                            output_line_open = True
                            separator = ", "
                            last_output_was_label = False
                    case '#':
                        print(f"0x{token[1:]}", end="")
                        output_line_open = True
                        separator = ", "
                        last_output_was_label = False
                    case '$':
                        print(f"0x{token[1:]}", end="")
                        output_line_open = True
                        separator = ", "
                        last_output_was_label = False
                    case '^':
                        print(f"{token[1:]}", end="")
                        if is_symbol_execute:
                            skip_next = True
                        output_line_open = True
                        separator = ", "
                        last_output_was_label = False
                    case '`':
                        print(f"{token[1:]}", end="")
                        output_line_open = True
                        separator = ", "
                        last_output_was_label = False
                    case 'S':
                        s = bytes.fromhex(token[1:]).decode(self._encoding)
                        if output_line_open:
                            print()
                            output_line_open = False
                            output_line_prefix_len = 0
                        has_dosliteral = (
                            i > 0
                            and tokens[i-1][0] == 'X'
                            and int(tokens[i-1][1:], 16) == xt_dosliteral
                        )
                        macro = "STRING" if has_dosliteral else "CSTRING"
                        print(" " * offset + f'{macro} "{_gas_escape(s)}"')
                        current_directive = None
                        separator = " " * offset
                        last_output_was_label = False
                    case 'F':
                        print(f"{getLabel(token[1:],labels)}f", end="")
                        output_line_open = True
                        separator = ", "
                        last_output_was_label = False
                    case 'B':
                        print(f"{getLabel(token[1:],labels)}b", end="")
                        output_line_open = True
                        separator = ", "
                        last_output_was_label = False
                    case 'L':
                        if output_line_open:
                            print()
                            output_line_open = False
                            output_line_prefix_len = 0
                        l = f"{getLabel(token[1:],labels)}:"
                        print(l, end="")
                        current_directive = None
                        output_line_open = True
                        output_line_prefix_len = len(l)
                        separator = " " * max(1, offset - len(l))
                        last_output_was_label = True
                    case 'E':
                        if output_line_open:
                            print()
                        print(f"END {symbol}")
                        output_line_open = False
                        output_line_prefix_len = 0
                        separator = ""
                        current_directive = None
                        labels = {}
                        last_output_was_label = False
                        in_word = False
            if output_line_open and (len(tokens) > 1 or len(tokens) == 1 and tokens[0][0] != 'L'):
                print()
                output_line_open = False
                output_line_prefix_len = 0

    def print_progress(self, type, lineno, info):
        """Print a default progress record for GUI-independent shell callbacks."""
        if not lineno:
            print("|%s=%s" % (type[:1], info))
        else:
            print ("|%s|%5d|%s" % (type[:1], lineno, info))

    def interact(self):
        """Run the interactive prompt and dispatch typed lines and directives.

        The loop maintains a file-like behavior context, refreshes prompt state,
        applies line preprocessing, handles shell-only commands, and sends normal
        Forth input to the target. It restores the serial timeout and working
        directory and pops the behavior context when the session ends.
        """
        self.progress_callback("Interact", None,
                               "Entering amforth interactive interpreter")
        # Use null filename "file" to capture interactive config
        self._config.push_file(None)
        try:
            self.find_prompt()
        except AMForthException as e:
            self.progress_callback("Error", None, str(e))
            self._config.pop_file()
            raise
        self._init_readline()
        in_comment = False
        while True:
            try:
                if self._in_debugger :
                    prompt="# "
                elif self._show_stack :
                    self._update_stack()
                    prompt=self._amforth_stack + "> "
                else:
                    if self._amforth_cpu:
                        prompt="("+self._amforth_cpu+")> "
                    else:
                        prompt="> "
                full_line = input(prompt)
            except EOFError as e:
                print("")
                break
            self._config.advance_line()
            self._serialconn.timeout = self._config.current_behavior.timeout
            try:
                os.chdir(self._config.current_behavior.working_directory)
            except OSError as e:
                errmsg = ("Failed to change to directory '%s': %s"
                          % (self._config.current_behavior.working_directory,
                             str(e)))
                self.progress_callback("Error", None, errmsg)
                raise AMForthException(errmsg)
            (line, in_comment,
             directive,
             directive_arg) = self.preprocess_line(full_line, in_comment,
                                                   self.interact_directives)
            try:
                if directive:
                    self.progress_callback("Directive", None, full_line)
                    if directive == "#exit":
                        break
                    elif directive == "#update-words":
                        self._update_words()
                        continue
                    elif directive == "#update-cpu":
                        self._update_cpu()
                        continue
                    elif directive == "#update-files":
                        self._update_files()
                        continue
                    elif directive == "#stack":
                        self._show_stack = not self._show_stack
                        continue
                    elif directive == "#edit":
                        if directive_arg:
                            self.edit_file(directive_arg.strip())
                        elif self._last_error:
                            self.edit_file(*self._last_error)
                        elif self._last_edited_file:
                            self.edit_file(self._last_edited_file)
                        else:
                            print("No file to edit")
                        continue
                    elif directive == "#show-symbols":
                        for i, s in enumerate(self._xt_addresses):
                            print(f"{self._xt_symbols[i]}={s:X}", end=" ")
                        print("\n")
                        for i, s in enumerate(self._var_addrs):
                            print(f"{self._var_symbols[i]}={s:X}", end=" ")
                        print("\n")
                        for i, s in enumerate(self._ram_area_addrs):
                            print(f"{self._ram_area_symbols[i]}={s:X}")
                        continue
                    elif directive == "#transpile":
                        self.transpile_file(directive_arg.strip())
                        continue
                    self.handle_common_directives(directive, directive_arg)
                    if directive == "#include" or directive == "#require":
                        self._update_words()
                    continue
                if in_comment or not line:
                    continue
                else:
                    self.send_line(line)
                    print (self.read_response_interactive())
            except AMForthException as e:
                print ("Error: " + str(e))
        self._config.pop_file()
        self._serialconn.timeout = self._config.current_behavior.timeout
        try:
            os.chdir(self._config.current_behavior.working_directory)
        except OSError as e:
            errmsg = ("Failed to change to directory '%s': %s"
                      % (self._config.current_behavior.working_directory,
                         str(e)))
            self.progress_callback("Error", None, errmsg)
            raise AMForthException(errmsg)
        self.progress_callback("Interact", None,
                               "Leaving interactive interpreter")

    def _init_readline(self):
        """Initialize line editing, history, completion, and target metadata."""
        if not self._readline_initialized:
            readline.set_completer_delims(" ")
            readline.set_completer(self._rlcompleter)
            if platform.system() == 'Darwin':
                readline.parse_and_bind('bind ^I rl_complete')
            else:
                readline.parse_and_bind("tab: complete")
            histfn = os.path.join(os.path.expanduser("~"),
                                  ".frt-interact.history")
            try:
                readline.read_history_file(histfn)
            except IOError as e:
                pass
            self._update_words()
            self._update_cpu()
            self._update_files()
            self._load_symbols()
            self._update_uploaded_files()
            atexit.register(readline.write_history_file, histfn)

    def _update_words(self):
        """Refresh the target word list and only reload it when the dictionary changes."""
        # get all words that are available in the search order
        self.progress_callback("Information", None, "getting words")
        self.send_line("base @ decimal dp u. base !")
        dp = self.read_response()
        if dp[-3:] != " ok":
            self.progress_callback("Error",None,"setting base")
            return 
        dp = int(dp[:-3])
        if self._amforth_dp != dp:
            self._amforth_dp = dp
            self.send_line("words")
            words = self.read_response()
            if words[-3:] != " ok":
                self.progress_callback("Error",None,"setting base")
                return 
            self._amforth_words = words.split(" ") + self.interact_directives

    def _update_stack(self):
        """Refresh the target data-stack display."""
        # get current state of mcu Forth data stack
        self.send_line(".s")
        words=self.read_response()
        if words[-3:] != " ok":
            self.progress_callback("Error",None,"getting stack")
            return
        self._amforth_stack=words[:-3]
            
    def _update_cpu(self):
        """Detect the target CPU and load its register definitions."""
        self.progress_callback("Information", None, "getting MCU name..")
        self.send_line("s\" cpu\" environment search-wordlist drop execute itype")
        words = self.read_response()
        if words[-3:] != " ok":
            self.progress_callback("Error",None,"update CPU")
            return 
        mcudef = words[:-3].lower()
        self._amforth_regs = {}
        if mcudef.startswith("msp"):
            flavor="msp430"
        else:
            if mcudef.startswith("rv"):
                flavor="risc-v"
            elif mcudef.startswith("cortex"):
                flavor="arm"
            else:
                flavor="avr8"
        self._search_list.insert(0,os.path.abspath(os.path.join(os.path.dirname(sys.argv[0]),"..", flavor, "lib")))
        self._search_list.insert(0,os.path.abspath(os.path.join(os.path.dirname(sys.argv[0]),"..", flavor, "devices",mcudef)))
        sys.path.insert(1,os.path.join(os.path.dirname(sys.argv[0]),"..", flavor, "devices",mcudef))
        try:
          from device import MCUREGS
          self._amforth_regs=MCUREGS
          self._amforth_cpu = words[:-3]
          self.progress_callback("Information", None, "successfully loaded register definitions for " + mcudef)
        except:
          self.progress_callback("Warning", None, "failed loading register definitions for " + mcudef + " (" + flavor + ")  .. continuing")

    def _update_files(self):
      """Index host source files and assembly word files for include and editing."""
      self.progress_callback("Information", None, "getting filenames on the host")
      self._filedirs = {}
      self._word_files = {}
      search_paths = []
      ignored_dirs = {".git", ".github", "build", "dist", "tools", "toolchain"}

      def allowed_search_path(path):
        return (os.path.isdir(path)
                and not ignored_dirs.intersection(os.path.normpath(path).split(os.sep)))

      for entry in self._search_list:
        if entry == "." or entry.startswith("./"):
          bases = [os.path.realpath(os.curdir)]
          pattern = "" if entry == "." else entry[2:]
        elif entry.startswith("~/"):
          bases = [self._amforth_root]
          pattern = entry[2:]
        elif os.path.isabs(entry):
          bases = [""]
          pattern = entry
        else:
          # Resolve relative entries from the working directory and its
          # ancestors through the AmForth root.
          base = os.path.realpath(os.curdir)
          amforth_root = os.path.realpath(self._amforth_root)
          bases = [base]
          while base != amforth_root and os.path.commonpath((base, amforth_root)) == amforth_root:
            parent = os.path.dirname(base)
            if parent == base:
              break
            base = parent
            if base not in bases:
              bases.append(base)
          if amforth_root not in bases:
            bases.append(amforth_root)
          pattern = entry

        seen_paths = set(search_paths)
        for base in bases:
          candidate = os.path.join(base, pattern) if base else pattern
          paths = (glob.glob(candidate, recursive="**" in candidate)
                   if glob.has_magic(candidate) else [candidate])
          for path in sorted(paths):
            if path not in seen_paths and allowed_search_path(path):
              search_paths.append(path)
              seen_paths.add(path)

      for p in search_paths:
        self.progress_callback("Information", None, "  Reading "+p)
        for root, dirs, files in os.walk(p):
          dirs[:] = [d for d in dirs if d not in ignored_dirs]
          for f in files:
#            print f
            fpath=os.path.realpath(os.path.join(root, f))
            fpathdir=os.path.dirname(fpath)
            if f in self._filedirs:
              # check for duplicates
              for d in self._filedirs[f]:
                if d==fpathdir:
                  fpath=None
              if fpath: self._filedirs[f].append(fpathdir)
            else:
              self._filedirs[f]=[fpathdir]

      for root, dirs, files in os.walk(self._amforth_root):
        dirs[:] = [d for d in dirs if d not in ignored_dirs]
        if os.path.basename(root) != "words":
          continue
        self.progress_callback("Information", None, "  Reading "+root)
        for f in files:
          if os.path.splitext(f)[1] not in (".s", ".S"):
            continue
          fpath = os.path.realpath(os.path.join(root, f))
          self._word_files.setdefault(f, []).append(fpath)
      for paths in self._word_files.values():
        paths.sort()

    def _update_uploaded_files(self):
       """Read the target's uploaded-wordlist and track files it already contains."""
       self.progress_callback("Information", None, "getting filenames from the controller")
       self.send_line("uploaded-wl show-wordlist")
       files = self.read_response()
       if files[-3:] != " ok":
         return # Something went wrong, just silently ignore
       for f in files.split(" "):
         self._uploaded.add(f)
       self.progress_callback("Information", None,  "already uploaded "+ ", ".join(self._uploaded)+" ")
       self._update_uploaded = True

    def _rlcompleter(self, text, state):
        """Provide readline completions for words, directives, files, and directories."""
        if state == 0:
            line_words = readline.get_line_buffer().split(" ")
            if line_words and line_words[-1] == text:
                line_words = line_words[:-1]
            while line_words and line_words[-1] == "":
                line_words = line_words[:-1]
            if line_words:
                if line_words[-1] in ["#require", "#include", "#edit", "#transpile"]:
                    self._rl_matches = [f for f in self._filedirs.keys()
                                          if f.startswith(text)]
                elif line_words[-1] == "#cd":
                    fnames = glob.glob(text + '*')
                    self._rl_matches = [f + "/" for f in fnames
                                        if os.path.isdir(f)]
                elif line_words[-1] == "#directive":
                    self._rl_matches = [w for w in ("all ", "uncommented ",
                                                    "commented ", "none ")
                                         if w.startswith(text)]
                elif line_words[-1] in ["#error-on-output",
                                        "#ignore-error", "#ignore-error-next"]:
                    self._rl_matches = [w for w in ["yes", "no"]
                                        if w.startswith(text)]
                elif line_words[-1] in ["#exit", "#update-words",
                                        "#timeout", "#timeout-next"]:
                    self._rl_matches = []
                else:
                    self._rl_matches = [w + " "  for w in self._amforth_words+
                                        list(self._amforth_regs.keys())
                                        if not text or w.startswith(text)]
            else:
                self._rl_matches = [w + " " for w in self._amforth_words+
                                    list(self._amforth_regs.keys())
                                    if not text or w.startswith(text)]
            if self._rl_matches:
                return self._rl_matches[0]
            else:
                return None
        else:
            if state < len(self._rl_matches):
                return self._rl_matches[state]
            else:
                return None

    def edit_file(self, filename, lineno=0):
        """Open a source file in the configured editor at an optional line."""
        if self.editor:
            # Have to construct command line differently for different
            # editors to be able to move to specific line...
            exename = os.path.basename(self.editor)
            if exename in ["emacs", "emacsclient", "nano"]:
                cmd = [self.editor, "+" + str(lineno), filename]
            elif exename in ["vi", "vim"]:
                cmd = [self.editor, filename, "+" + str(lineno)]
            elif exename in [ "mcedit", "code" ]:
                cmd = [self.editor, " " + filename, ":" + str(lineno)]
            elif exename == "gedit":
                cmd = [self.editor, "-b", filename, "+" + str(lineno)]
            elif exename == "pn.exe":
                cmd = [self.editor, " --line", " "+str(lineno)+" ", filename]
            else:
                cmd = [self.editor, filename]
            try:
                subprocess.call(cmd)
                self._last_edited_file = filename
            except OSError as e:
                raise AMForthException("Could not start editor: "+self.editor)
        else:
            raise AMForthException("No editor specified.  Use --editor or EDITOR environment variable")

_symbolCharTable = {
#    "?": "q", "<": "Lt", ">": "Gt", "=": "Eq", "|": "Bar",
    "?": "q", "<": "Lt", ">": "2", "=": "Eq", "|": "Bar",
    "+": "Plus", "-": "Minus", "!": "Bang", "@": "At", "#": "Hash",
    "$": "Dollar", "%": "Percent", "^": "Caret", "&": "Amp",
    "*": "Star", "(": "Lparen", ")": "Rparen", "[": "Lbrack",
#    "]": "Rbrack", "_": "Under", "\\": "Backslash",
    "]": "Rbrack", "\\": "Backslash", "{": "Lbrace", "}": "Rbrace",
    "/": "Slash", "~": "Tilde", "`": "Backtick", "'": "Apostrophe",
    ",": "Comma", ".": "Dot", '"': "Quo", ":": "colon",
    ";": "Semi"
}

def _gas_escape(s):
    """Escape a string for a GAS double-quoted macro argument.

    Uses `\\\\` for backslashes and `\\xHH` hex escapes for `"` and control
    bytes.  Because GAS `\\x` greedily consumes following hex digits, any
    immediately following hex digit is also `\\xHH`-escaped until a non-hex
    character or end of string.  `tools/refcard.py` decodes `\\\\` and `\\xHH`.
    """
    out = []
    after_hex = False
    for ch in s:
        code = ord(ch)
        if ch == "\\":
            out.append("\\\\")
            after_hex = False
        elif ch == '"' or code < 0x20 or code == 0x7F or (after_hex and ch in "0123456789abcdefABCDEF"):
            out.append(f"\\x{code:02x}")
            after_hex = True
        else:
            out.append(ch)
            after_hex = False
    return "".join(out)

def nameToSymbol(s):
    """Convert a Forth name into a suitable name for a Python function.
       This is needed only at compile time, so speed is not important.
       Prepend "n" to a leading digit, convert other non-alphanumeric
       characters to alphanumerics based on _symbolCharTable."""

    if s[0].isdigit():
        s = "n" + s
    nonalnum = list(set(re.findall(r"\W", s, re.ASCII)))
    for k in nonalnum:
        r = _symbolCharTable.get(k)
        if r:
            s = s.replace(k, r)
        else:
            return None
    return s.upper()

def getLabel(label, labels):
    if label in labels:
        return labels[label]
    else:
        l = len(labels)+1
        labels[label] = l
        return l

if __name__ == "__main__":
    sys.exit(AMForth().main())
