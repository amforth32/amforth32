---
name: amforth-transpiler
description: >-
  Transpile Forth source files (.tpf, .f, .frt, etc.) into AmForth32 GNU
  Assembler ITC word files (.s) using `tools/amforth-shell.py` (`#transpile`,
  `--transpile`, `--to`) against a QEMU or physical target built with
  `WANT_TRANSPILER == YES`. Use this skill when writing or updating transpiled
  Forth sources in `src/` directories (`core/src/`, `arm/src/`, `rv/src/`,
  `<arch>/mcu/<target>/src/`), regenerating sibling `words/*.s` files, using
  `{{ ... }}` assembly pass-through or `<<$` assembler symbols, or testing and
  troubleshooting transpiler output.
---

# AmForth32 Transpiler

Use this workflow to compile Forth source files into GNU Assembler ITC word
definitions (`.s`) using AmForth32's two-half transpiler:

- **Target side (Forth)**: `core/words/tpile.s` (sourced from `core/src/tpile.f`)
  and `WANT_TRANSPILER == YES` hooks emit a token stream while compiling into
  RAM under `+tpile` / `-tpile`.
- **Host side (Python)**: `tools/amforth-shell.py` handles comments and
  `{{ ... }}` pass-through blocks, uploads lines under `+tpile`, collapses
  adjacent branch labels, resolves XT addresses via `build/amforth.sym` (plus
  words transpiled earlier in the same session), and emits formatted GAS ITC
  macros.

## 1. Repository Conventions (`src/` → `words/`, `.tpf`)

- **Directory layering**: Place transpiled Forth sources in the `src/` directory
  sibling to the target `words/` directory, matching AmForth32's source layers:
  - `core/src/` → `core/words/` (shared, architecture-independent words)
  - `arm/src/` → `arm/words/` and `rv/src/` → `rv/words/` (architecture-specific words)
  - `<arch>/mcu/<target>/src/` → `<arch>/mcu/<target>/words/` (MCU/board-specific words)
  - `amforth-shell.py` indexes `src` (in CWD and ancestor directories up to the
    repo root) and `~/core/src` by default.
- **File extension**: Use `.tpf` for transpiled Forth source files (e.g.
  `core/src/foo.tpf` → `core/words/foo.s`) to distinguish transpiler-targeted
  sources (which may contain `{{ ... }}`, `<<$`, `:~`, etc.) from ordinary
  loadable Forth files (`.f`, `.frt`). Older sources still use `.f` or `.frt`
  until migrated.

## 2. Prerequisites

1. **Transpiler enabled in target build**: The target's `config.inc` must set
   `.equ WANT_TRANSPILER, YES` (default in `core/config.inc` is `NO`; enabled by
   default in `arm/mcu/qemu` and `rv/mcu/qemu`). Because ITC output is
   architecture-independent for shared words, `arm/mcu/qemu` or `rv/mcu/qemu` is
   normally used even when regenerating `core/words/*.s`.
2. **Matching ELF & symbol table**: Ensure `build/amforth.elf` and
   `build/amforth.sym` exist and match the target firmware (`make all` in the
   MCU directory). If a source file references a newly added or renamed core
   word, rebuild the target firmware first so `build/amforth.sym` has its `XT_*`
   symbol.
3. **Host dependencies**: `pyserial` (`python3-serial`) and QEMU for QEMU
   targets.

## 3. Running the Transpiler

Run `make shell` from a transpiler-enabled MCU directory (typically
`arm/mcu/qemu` or `rv/mcu/qemu`). Always set `PYTHONUNBUFFERED=1` when stdout
is not a TTY.

### Regenerate an existing `.s` file in place (provenance header)

Any `.s` file under a `words/` directory with a provenance header
(`# transpiling <rel-path> on YYYY/MM/DD HH:MM:SS`) can be updated in place by
passing the `.s` file itself:

```bash
cd arm/mcu/qemu
printf '#transpile ~/core/words/value.s\n#exit\n' \
  | PYTHONUNBUFFERED=1 make shell SOCKET_PORT=4455
```

Or via `--transpile` in `ARGS` (redirect `</dev/null` so `-i` exits cleanly on
EOF and tears down QEMU):

```bash
cd arm/mcu/qemu
PYTHONUNBUFFERED=1 make shell SOCKET_PORT=4455 \
  ARGS="--transpile ../../../core/words/value.s" </dev/null
```

### Transpile a Forth source file to a specific `.s` file

Use `--transpile <src>` paired with `--to <dest>` (writes generated assembly to
`<dest>` alone while progress stays on stdout):

```bash
cd arm/mcu/qemu
PYTHONUNBUFFERED=1 make shell SOCKET_PORT=4455 \
  ARGS="--transpile ../../../core/src/value.f --to ../../../core/words/value.s" </dev/null
```

Multiple `--transpile` / `--to` flags are matched positionally (at most as many
`--to` as `--transpile`). Omitting `--to` for a Forth source prints the
generated assembly to stdout.

### Interactive session (`make shell`)

Inside an interactive `make shell` session (QEMU socket or physical
`MODEM=/dev/...`; do not overwrite or expose local `.env`):

```text
> #transpile ~/core/words/value.s
> #transpile ~/core/src/mtask.f
> empty.ram
> #exit
```

### Path resolution and shell-quoting gotchas

- **`~/` prefix**: Inside `amforth-shell.py`, `~/path` resolves relative to the
  AmForth repository root (not `$HOME`).
  - **Gotcha with `make shell ARGS=...`**: `Makefile` expands `$(ARGS)` unquoted
    in `/bin/sh`, so an unquoted `~/...` inside `ARGS="..."` will be expanded to
    `$HOME/...` by the shell! Use either a relative path from the MCU directory
    (`../../../core/src/...`) or single-quote it inside `ARGS`
    (`ARGS="--transpile '~/core/src/value.f'"`).
  - **`--to` paths**: `--to` uses `os.path.abspath(...)` directly (it does **not**
    treat `~/` as repo root), so pass a relative or absolute filesystem path.
- **Bare filenames / stems**: Passing a bare stem without an extension searches
  both source and `words/*.s` indexes and prompts interactively if ambiguous.
  Always pass explicit paths in scripted/agent runs.
- **Session symbol tracking & `empty.ram`**: `+tpile` compiles into RAM and
  `amforth-shell.py` remembers the newly defined `XT_*` names in `_tp_session`
  for subsequent `#transpile` calls in the same session. Send `empty.ram`
  between unrelated transpiles to reset RAM and clear `_tp_session`.
- **Sandbox note**: QEMU `make shell` binds/connects on `127.0.0.1:<port>` (and
  physical `make shell` opens `/dev/...`), so run outside a restricted sandbox
  if `Operation not permitted` occurs.

## 4. Writing Transpilable Forth Source

### Word definition kinds

Place each word definition on its own line. Use the `~` variants for
headerless/no-wordlist (`NO*`) words instead of `:noname`.

| Forth Source | Emitted GAS Macro | Notes |
| :--- | :--- | :--- |
| `: foo ... ;` | `COLON "foo", FOO` | End with `;i` for ISR exit (`XT_EXITI`) |
| `:~ foo ... ;` | `NOCOLON "foo", FOO` | Headerless colon word (visible under `+tpile`'s `nonly` order) |
| `:immed foo ... ;` / `: foo ... ; immediate` | `IMMED "foo", FOO` | Immediate colon word (`immediate` may follow `;` on the same or a later line) |
| `:immed~ foo ... ;` / `:~ foo ... ; immediate` | `NOIMMED "foo", FOO` | Headerless immediate colon word |
| `variable foo` / `variable~ foo` | `VARIABLE` / `NOVAR` | Single-cell RAM variable |
| `<n\|sym> nvariable foo` / `nvariable~` | `NVARIABLE` / `NONVAR` | `n`-cell RAM variable (`n` in decimal or symbol) |
| `<x\|sym> constant foo` / `constant~` | `CONSTANT` / `NOCON` | Numeric literal (hex) or assembler symbol |
| `<x\|sym> value foo` / `value~` | `VALUE` / `NOVAL` | Initialized value (hex literal or symbol) |
| `defer foo` | `DEFER "foo", FOO, 0` | Unbound defer (default `0`) |
| `' bar xdefer foo` / `<<$ XT_BAR xdefer foo` | `DEFER "foo", FOO, XT_BAR` | Defer with default XT (defined earlier, core, or forward symbol) |
| `<idx> user foo` | `UVAR "foo", FOO, <idx>` | User-area variable at decimal index `<idx>` |
| `create foo ...` / `create~ foo ...` | `DATA` / `NODATA` | Table data: `,` -> `.word`, `c,` -> `.byte`, `s,` -> `CSTRING`, `' w compile,` -> `.word XT_W`; auto-closed before the next word or EOF (`tpile.end` optional) |
| `synonym new old` / `alias new old` | `CODEALIAS` / `COLONALIAS` | Aliases native code words and colon words (use `{{ IMMEDALIAS ... }}` for immediate aliases) |

### Assembler symbols (`<<$` and `symbol`)

Use `<<$ NAME` (or backward-compatible alias `symbol NAME`) to emit assembler or
linker symbols (`.equ`, `XT_*`, `RAM_*`, `USER_*`, error codes `E*`):

- **Inside colon definitions**: `<<$ USER_STATUS +` emits
  `.word XT_DOLITERAL, USER_STATUS, XT_PLUS`. (In target RAM, `<<$` compiles a
  guard `ETPSYM throw` so the untranspiled RAM stub cannot run.)
- **Direct XT call folding**: `<<$ XT_LBRACKET execute` folds directly to
  `.word XT_LBRACKET` (no `XT_DOLITERAL` or `XT_EXECUTE`).
- **Interpret mode (defining words & tables)**:
  - `<<$ XT_ORDERDOTONLY value~ tpile.saved.order`
  - `<<$ TEST_NVAR_LEN nvariable buf`
  - `<<$ XT_LATER xdefer my-defer`
  - `<<$ WORD_SYM ,` and `<<$ BYTE_SYM c,` inside `create ... tpile.end`
  - Outside `+tpile`, passing a symbol to a defining word or literal throws
    `ETPSYM` (except `xdefer`, which stores `0`).

### Assembly pass-through (`{{ ... }}`)

Wrap raw GNU Assembler directives or hand-written code in `{{ ... }}` (always
prefer `{{ ... }}` over legacy single-brace `{ ... }` to avoid clashes with
Forth brace words/locals):

```forth
{{
    CONSTANT "taskn", TASKN, TASKN
    END TASKN
}}

: demo \# ( n -- n ) example
{{ .if WANT_DEBUGGER == YES }}
    dup
{{ .endif }}
    {{ .word XT_DOBRANCH, PFA_QUIT }} ;
```

Rules for pass-through blocks:
- Delimiters may appear anywhere on a non-comment line (single-line, inline
  mixed with Forth, or multi-line).
- Common leading indentation inside the block is stripped (`textwrap.dedent`);
  delimiter-only lines emit blank lines.
- Braces inside `\` line comments are ignored.
- Unclosed blocks raise `AMForthException` and `-tpile` still runs in `finally`
  to restore target state.

### Comments & reference-card signatures

- **File/standalone comments**: `\` lines become `# ...` (`\ # SPDX-...` emits
  `# SPDX-...`).
- **Word header signature**: Same-line `( in -- out ) \ desc` or
  `\# ( in -- out ) desc` becomes `/* ( in -- out ) desc */` on the macro line
  (used by `tools/refcard.py`).
- **Word docblock**: A `\` or `( ... )` comment block immediately preceding a
  word definition becomes a `/* ... */` block after the macro header.

## 5. Writing Portable & Transpilable Forth

Follow these guidelines so transpiled `.s` files stay portable across ARM,
RISC-V, and different MCU configurations:

- **One defining word per line**: The host starts a new macro only when the
  first token emitted by a line is a word header (`W*`). Do not put two
  definitions on one line.
- **DATA tables (`create` / `create~`)**: Open `DATA` / `NODATA` tables are
  automatically closed with `END <SYM>` before the next defining word or EOF
  (so standard Forth `create` tables need no `tpile.end`, keeping them loadable
  outside `+tpile` and on `WANT_TRANSPILER == NO` builds). Contiguous
  `{{ ... }}` lines (no preceding blank line) stay inside the table before
  `END`; blank-line-separated pass-through blocks fall outside `END`. Use
  `' word compile,` or `<<$ XT_WORD ,` for XT entries:
  ```forth
  create dispatch
      $12 ,  $5a c,  s" hi" s,
      ' dup compile,  <<$ XT_LATER ,
  ```
- **Explicit `tpile.end` (optional, transpiler-only)**: Closes a `DATA` table
  early and clears `tpile.data?`. Use it only when non-defining top-level Forth
  code runs right after a `create` table (preventing any `,`/`c,`/`s,` it calls
  from appending to the table) or to place `END` right before an adjacent
  `{{ ... }}` block without a separating blank line. Omit it in files that must
  also load outside `+tpile` (`tpile.end` lives in `no-wordlist` and requires
  `WANT_TRANSPILER == YES`):
  ```forth
  create tbl  $12 ,  $34 ,  tpile.end
  {{
      IMMEDALIAS "foo", FOO, BAR
      END FOO
  }}
  ```
- **Use `[']` (or `xliteral`) for XT literals**: `[ ' word literal ]` emits a
  raw target hex address (`#...`). Use `['] word` (emits `XT_DOXLITERAL,
  XT_WORD`), `[ ' word compile, ]` (direct call), or `<<$ XT_WORD execute`
  (folded direct call to a forward/external XT).
- **Use `xdefer` for default deferred actions**: `defer foo` always emits
  `DEFER "foo", FOO, 0`. Use `' bar xdefer foo` (existing word) or
  `<<$ XT_BAR xdefer foo` (forward symbol) when a default is needed.
- **Use `{{ .if ... }}` instead of `[if]` or `||`**: Forth-time `[if]`/`[else]`/
  `[then]` and `||` evaluate on the QEMU target during transpilation, baking
  that build's config into the generated `.s`. Guard optional features with GAS
  directives instead:
  ```forth
  {{ .if WANT_DEBUGGER == YES }}
      dup
  {{ .endif }}
  ```
- **Use `<<$` instead of hardcoded addresses/constants**: Emit `.equ`, `RAM_*`,
  `USER_*`, error codes (`E*`), and forward `XT_*` symbolically with `<<$ NAME`.
- **`user` indexes must be integer literals**: `<idx> user foo` range-checks
  `0..USER_VARS-1` at compile time and does not accept `<<$` symbols.
- **Headerless words**: `+tpile` switches search order to `nonly` so headerless
  (`NOCOLON`/`NOCODE`) words are found during transpilation and `-tpile`
  restores `cfg-order`.
- **Self-transpiling `core/src/tpile.f`**: Keep `:immed <<$` defined last in
  `tpile.f` so it does not shadow the active `<<$` while compiling earlier words
  in the same file.

## 6. Known Limitations & Unsupported Constructs

- **`:noname`**: Leaves an anonymous RAM XT with no header or symbol;
  downstream `constant`/`value`/`literal`/`,` emit it as a raw hex number.
  Use `:~ <name>` (`NOCOLON`) instead:
  ```forth
  :~ helper ( n -- n ) 1+ ;
  : caller ( -- xt ) ['] helper ;
  ```
- **`does>` and `<builds ... does>`**: Parent words embed arch-specific
  machine-code trampolines (Thumb-2 / PC-relative RV `auipc`+`jalr`), and child
  instantiation patches the child's CFA/FFA in RAM after header creation. Use
  explicit words or `{{ ... }}` pass-through instead.
- **`allot` / `dallot` / `align` / `dalign` in DATA tables**: Emit no tokens
  (`.space` / `.p2align` are not generated). Use `nvariable` / `nvariable~` for
  zeroed RAM buffers, or contiguous pass-through inside `create`:
  ```forth
  create buf
      $12 c,
      {{ .p2align 2 }}
      {{ .space 16 }}
  ```
- **Runtime-only defining words**: `table`/`ntable` (embed raw RAM `dp`),
  `wordlist` (allocates a RAM wordlist cell), and `:code`/`code` (raw inline
  machine code). Use `create`/`create~` for static tables, or
  `{{ CODEWORD ... }}` pass-through for native words.
- **Assembler-only defining macros**: `PVALUE`/`NOPVAL`, `UDEFER`,
  `DVARIABLE`/`NODVAR`, and `IMMEDALIAS` have no Forth defining word
  (`synonym`/`alias` only support native code and colon words, not immediate
  words). Emit them with `{{ ... }}` pass-through:
  ```forth
  {{
      PVALUE "vp", VP, vp0
      END VP
  }}
  {{
      IMMEDALIAS "symbol", SYMBOL, LTLTDOLLAR
      END SYMBOL
  }}
  ```
- **Interpret-time state mutations (`to`, `is`, `!`, `c!`, `2!` outside a
  definition)**: Modify target RAM only and emit no assembly. Initialize static
  defaults with `value`/`value~`/`xdefer`, or run mutations in a boot word.
  *(Inside colon definitions, `to`, `is`, and `postpone` are all supported.)*
- **Unresolved addresses in output**: If the generated `.s` contains raw hex
  addresses or `RAM_SIZE+<n>` where an `XT_*` symbol was expected, the word was
  not in `build/amforth.sym` or `_tp_session`. Rebuild the target firmware or
  use `<<$ XT_... execute`.

## 7. Verification & Testing

After transpiling or changing transpiler logic:

1. **Inspect the generated `.s` diff**: Confirm the provenance header is
   relative to the repo root, no unexpected raw hex / `RAM_SIZE+...` addresses
   appeared, stack-effect `/* ... */` comments are intact, and every word closes
   with `END <SYMBOL>`.
2. **Rebuild affected targets** (verifies GAS assembly with `--warn --fatal-warnings`):
   ```bash
   make -C arm/mcu/qemu TARGET=MPS2 all
   make -C rv/mcu/qemu all
   ```
3. **Run transpiler tests**:
   - Host Python unit tests (fast, no QEMU required):
     ```bash
     python3 -m unittest discover -s tests/transpiler -v
     ```
   - End-to-end QEMU + GAS fixture tests (`tests/transpiler/cases/*.test`):
     ```bash
     make -C arm/mcu/qemu TARGET=MPS2 test-transpiler
     make -C rv/mcu/qemu test-transpiler
     ```
     Useful options: `CASE='08-passthrough*'`, `VERBOSE=1`, `ISOLATE=1`,
     `NO_ASSEMBLE=1`, `UPDATE=1` (rewrite `=== Expected ===` sections after an
     intentional formatting change).
   - Target Forth token tests (after `WANT_IGNORECASE=1 make all`):
     ```bash
     make -C arm/mcu/qemu TARGET=MPS2 test TEST=tpile
     ```
