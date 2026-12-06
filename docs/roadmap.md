# Roadmap

## v0.1 — core

- Parser estricto G1–G20, interpolación I1–I9.
- `parseEnv`, `readEnv`, `loadEnv`, `applyEnv`.
- `Env`, getters tipados, `require`, `envFiles`.
- `validate`/`validateFile` contra `.env.example`.
- Precedencia proceso > archivo posterior > archivo anterior > default.
- Carga atómica ante errores de parseo.
- Errores sin valores; `Env` sin `$`.
- Tests, CI de layering y cobertura de gramática.

## v0.2 — `loam/schema`

- `newSchema`, builders `text`/`integer`/`boolean`/`port`/`oneOf`.
- `EnvKey[T]` tipadas y `CheckedEnv`.
- `loadEnv(paths, contract)` con validación antes de aplicar.
- Defaults, rangos, enums, `secret`, `nonEmpty`.
- `example(contract)` para generar `.env.example`.
- Tests de tipos, rangos, secretos, sobrantes y atomicidad.

## Siguiente — `loam/derive` (prioridad media)

- `loadConfig[Config](env)` sobre el mismo contrato.
- Convención `camelCase` → `SCREAMING_SNAKE` y defaults desde el tipo.
- Rename/secret/restricciones explícitas cuando haya un caso real.
- Ver `docs/derive.md`. No empieza hasta que `loam/schema` esté estable.

## Después, solo con un caso real

- `override` explícito (`LoadMode`).
- `url`, `regex`, `minLen`/`maxLen` en el schema.
- Validación cruzada (`superRefine`).
- CLI `loam run/check/show`.
- `.env` cifrado (probablemente un paquete aparte, estilo dotenvx).
- `stringify`/render de un `Env` para escribir archivos.