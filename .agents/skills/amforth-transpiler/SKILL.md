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
| `:immed foo ... ;` | `IMMED "foo", FOO` | Immediate colon word |
| `:immed~ foo ... ;` | `NOIMMED "foo", FOO` | Headerless immediate word |
| `variable foo` / `variable~ foo` | `VARIABLE` / `NOVAR` | Single-cell RAM variable |
| `<n\|sym> nvariable foo` / `nvariable~` | `NVARIABLE` / `NONVAR` | `n`-cell RAM variable (`n` in decimal or symbol) |
| `<x\|sym> constant foo` / `constant~` | `CONSTANT` / `NOCON` | Numeric literal (hex) or assembler symbol |
| `<x\|sym> value foo` / `value~` | `VALUE` / `NOVAL` | Initialized value (hex literal or symbol) |
| `defer foo` | `DEFER "foo", FOO, 0` | Unbound defer (default `0`) |
| `' bar xdefer foo` / `<<$ XT_BAR xdefer foo` | `DEFER "foo", FOO, XT_BAR` | Defer with default XT (defined earlier, core, or forward symbol) |
| `<idx> user foo` | `UVAR "foo", FOO, <idx>` | User-area variable at decimal index `<idx>` |
| `create foo ... tpile.end` / `create~` | `DATA` / `NODATA` | Table data: `,` -> `.word`, `c,` -> `.byte`, `s,` -> `CSTRING`; close with `tpile.end` |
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

## 5. Known Limitations & Gotchas

- **Unsupported constructs** (see `core/src/tpile.f` header):
  - `:noname` — use `:~ <name>` (`NOCOLON`) instead.
  - `does>` — parent/child defining words cannot be transpiled directly.
  - `postpone` — use `[compile]` or `[ ' word compile, ]`.
  - `to` — works for standard `value`s (`XT_DOTO, XT_<NAME>`), but inspect
    output carefully for non-standard/PVALUE targets.
- **Unresolved addresses in output**: If the generated `.s` contains raw hex
  addresses or `RAM_SIZE+<n>` where an `XT_*` symbol was expected, the word was
  not in `build/amforth.sym` or `_tp_session`. Rebuild the target firmware or
  use `<<$ XT_... execute`.
- **Headerless words**: `+tpile` switches search order to `nonly` so headerless
  (`NOCOLON`/`NOCODE`) words are found during transpilation and `-tpile`
  restores `cfg-order`.
- **Shared `core/words/*.s` portability**: Guard optional config features with
  `{{ .if WANT_... == YES }}` / `{{ .endif }}` and use `<<$` symbols instead of
  target-specific numeric addresses.
- **Self-transpiling `core/src/tpile.f`**: Keep `:immed <<$` defined last in
  `tpile.f` so it does not shadow the active `<<$` while compiling earlier words
  in the same file.

## 6. Verification & Testing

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
