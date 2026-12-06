# loam — agent notes

- loam is a leaf: `std` only. Never import `vessel`, `stratus`, `siphon`,
  `breeze`, `anchor`, `helm`, `jot`, `pulse`, `sigil`, `glyph`, `aegis` or
  `oath` from `src/`. `ci/check_layering.sh` enforces it.
- The core (`loam.nim`, errors, values, parse, load) must not import
  `loam/schema`. Schema imports the core, not the other way around.
- The model module is `loam/values`, not `loam/env`, so `import loam` does not
  put the identifier `env` in scope. A module-level `let env = ...` must keep
  compiling; do not rename it back.
- Keep `examples/core` (core-only) and `examples/app` (contract) compiling and
  in sync with the README how-to.
- One grammar, documented in `docs/grammar.md` with IDs G1–G20 and I1–I9.
  Every rule has a fixture; `ci/check_grammar.sh` fails if coverage drifts.
  Never add YAML `KEY: VALUE`, bare `$VAR`, `$(cmd)`, or a compatibility mode.
- Process environment always wins. No `override` in v1. Files are merged
  before `putEnv`, and only missing keys are filled.
- Parse/merge/resolve/validate before mutating the process. A parse error or a
  failed contract must leave the process untouched. An OS error during
  `putEnv` may leave a partial update; return it with the key.
- Errors are values. `EnvError` may contain file, line, key and a safe detail;
  never the value or the raw line. `Env` deliberately has no `# loam — agent notes

- loam is a leaf: `std` only. Never import `vessel`, `stratus`, `siphon`,
  `breeze`, `anchor`, `helm`, `jot`, `pulse`, `sigil`, `glyph`, `aegis` or
  `oath` from `src/`. `ci/check_layering.sh` enforces it.
- The core (`loam.nim`, errors, values, parse, load) must not import
  `loam/schema`. Schema imports the core, not the other way around.
- The model module is `loam/values`, not `loam/env`, so `import loam` does not
  put the identifier `env` in scope. A module-level `let env = ...` must keep
  compiling; do not rename it back.
- Keep `examples/core` (core-only) and `examples/app` (contract) compiling and
  in sync with the README how-to.
- One grammar, documented in `docs/grammar.md` with IDs G1–G20 and I1–I9.
  Every rule has a fixture; `ci/check_grammar.sh` fails if coverage drifts.
  Never add YAML `KEY: VALUE`, bare `$VAR`, `$(cmd)`, or a compatibility mode.
- Process environment always wins. No `override` in v1. Files are merged
  before `putEnv`, and only missing keys are filled.
- Parse/merge/resolve/validate before mutating the process. A parse error or a
  failed contract must leave the process untouched. An OS error during
  `putEnv` may leave a partial update; return it with the key.
; do not add
  one. `EnvError.# loam — agent notes

- loam is a leaf: `std` only. Never import `vessel`, `stratus`, `siphon`,
  `breeze`, `anchor`, `helm`, `jot`, `pulse`, `sigil`, `glyph`, `aegis` or
  `oath` from `src/`. `ci/check_layering.sh` enforces it.
- The core (`loam.nim`, errors, values, parse, load) must not import
  `loam/schema`. Schema imports the core, not the other way around.
- The model module is `loam/values`, not `loam/env`, so `import loam` does not
  put the identifier `env` in scope. A module-level `let env = ...` must keep
  compiling; do not rename it back.
- Keep `examples/core` (core-only) and `examples/app` (contract) compiling and
  in sync with the README how-to.
- One grammar, documented in `docs/grammar.md` with IDs G1–G20 and I1–I9.
  Every rule has a fixture; `ci/check_grammar.sh` fails if coverage drifts.
  Never add YAML `KEY: VALUE`, bare `$VAR`, `$(cmd)`, or a compatibility mode.
- Process environment always wins. No `override` in v1. Files are merged
  before `putEnv`, and only missing keys are filled.
- Parse/merge/resolve/validate before mutating the process. A parse error or a
  failed contract must leave the process untouched. An OS error during
  `putEnv` may leave a partial update; return it with the key.
 is safe. `Env`, `Contract`, `SchemaBuilder`, `CheckedEnv`
  and `ParsedEntry` define a safe `repr`; do not remove it or add field dumps.
  `std/repr` of a container can bypass the element `repr`; never put these
  values in a debug container.
- `readEnv` is I/O without process mutation. `loadEnv` is read + apply.
  `loadEnv(paths, contract)` is read + validate + apply.
- `Env` is an immutable snapshot. Do not add setters. Getter defaults apply
  only when a key is missing; a present invalid value is `eeInvalidValue`.
- `loam/schema`: `EnvKey[T]` is the typed handle. `CheckedEnv` is only built by
  `loadEnv(paths, contract)`; its `[]` is total after `Ok`. Defaults are not
  injected into the process.
- `example(contract)` is the source for `.env.example`. Keep it deterministic
  and keep secrets empty. A secret default must not appear in comments either.
- `envFiles(mode)` returns names only; it never reads APP_ENV/NODE_ENV. The app
  passes the mode explicitly.
- `loadEnv` must run before the stratus pool or any thread reads env, because
  `std/envvars` caches per thread.
- `docs/derive.md` is the next step, priority medium, after schema is stable.
  Do not add a `Config` macro before the runtime contract is settled.
- Run `NIMONY=$HOME/Development/projects/nimony-src/bin/nimony ./ci/check.sh`.