# API

`import loam` trae el core. `import loam/schema` es opt-in.

## Tipos

| Tipo | Qué es |
|---|---|
| `Env` | Vista inmutable del entorno efectivo. Sin `# API

`import loam` trae el core. `import loam/schema` es opt-in.

## Tipos

| Tipo | Qué es |
|---|---|
; `repr` seguro (solo cuenta claves). |
| `EnvError` | `kind`, `file`, `line`, `key`, `detail`. Nunca contiene el valor. |
| `EnvErrorKind` | `eeIo`, `eeMissingFile`, `eeSyntax`, `eeLimit`, `eeDuplicateKey`, `eeInvalidKey`, `eeMissingVar`, `eeCycle`, `eeMissingKey`, `eeUnexpectedKey`, `eeInvalidValue`. |
| `ParsedEntry` | Entrada cruda del parser. Avanzado; no la usa una app normal. |
| `SchemaBuilder` | Constructor mutable de un `loam/schema` contract. |
| `Contract` | Contrato congelado por `finish()`. |
| `EnvKey[T]` | Clave tipada devuelta por los builders del schema. `repr` solo muestra el nombre. |
| `CheckedEnv` | Env validado; `env[key]` es total. Solo lo construye `loadEnv(paths, contract)`. `repr` seguro. |

## Core: texto y archivos

| Proc | Qué hace |
|---|---|
| `emptyEnv()` | Un `Env` vacío; se usa como base en `parseEnv`. |
| `parseEnv(text; base = emptyEnv(); file = "")` | Parsea texto puro, resuelve interpolación contra `base`, devuelve un `Env` con las claves del texto. No toca el proceso. El `base` no se mergea al resultado: `validate` sobre ese `Env` no ve las claves de `base`. |
| `parseEntries(text; file = "")` | Devuelve las entradas crudas; avanzado. |
| `parseKeys(text; file = "")` | Devuelve solo las claves; lo usa `validate`. |
| `resolveEntries(entries; base)` | Resuelve interpolación sobre entradas ya parseadas; avanzado. |
| `validate(env; exampleText; exampleFile = ".env.example")` | Devuelve `seq[EnvError]` por claves faltantes o sobrantes. |
| `validateFile(env; path = ".env.example")` | Lee el ejemplo y llama `validate`; un archivo ausente/directorio es un `EnvError`. |
| `processEnv()` | Snapshot del entorno del proceso. |
| `readEnv(paths)` | Lee, mergea (el posterior gana) e interpola. **No muta** el proceso. |
| `applyEnv(env)` | Hace `putEnv` solo de claves de archivo que el proceso no define. Devuelve cuántas aplicó. |
| `loadEnv(paths)` | `readEnv` + `applyEnv`. El camino canónico de una app. |
| `loadEnv(path = ".env")` | Igual, con una sola ruta. |
| `envFiles(mode; dir = ".")` | Devuelve `.env`, `.env.<mode>`, `.env.local`, `.env.<mode>.local`. No carga nada. |

## Core: `Env`

| Proc | Semántica |
|---|---|
| `has(env, key)` | `true` si la clave existe, aunque el valor sea vacío. |
| `keys(env)` | Todas las claves efectivas (proceso + archivos). |
| `fileKeys(env)` | Claves que vinieron de archivos, aunque el proceso las pise. |
| `loadedFiles(env)` | Archivos que existieron y se parsearon. |
| `len(env)` | Cantidad de claves efectivas. |
| `originOf(env, key)` | `(file, line)`; `("", 0)` para proceso. |
| `getString(env, key)` | `Ok("")` si existe vacía; `Err(eeMissingKey)` si falta. |
| `getString(env, key, default)` | Default solo si falta. |
| `getInt(env, key)` | Decimal estricto; falta o inválido es `Err`. |
| `getInt(env, key, default)` | Default si falta; inválido sigue siendo `Err`. |
| `getBool(env, key)` | Solo `true/false/1/0`, case-insensitive. |
| `getBool(env, key, default)` | Default si falta; otro valor es `Err`. |
| `getPort(env, key)` | `0..65535`; falta o fuera de rango es `Err`. |
| `getPort(env, key, default)` | Default si falta; inválido sigue siendo `Err`. |
| `require(env, key)` | `Err` si falta o si el valor es vacío. |

Regla: un default **no** tapa un valor presente e inválido. Si la clave está
en el archivo y no parsea, el getter devuelve `Err`.

## Schema

| Proc | Qué hace |
|---|---|
| `newSchema()` | Crea un `SchemaBuilder`. |
| `text(key; secret = false; nonEmpty = false)` | Clave requerida `string`. |
| `text(key, default; secret = false; nonEmpty = false)` | Clave opcional `string`. |
| `integer(key; min = low(int); max = high(int); secret = false)` | Clave requerida `int`. |
| `integer(key, default; min = low(int); max = high(int); secret = false)` | Clave opcional `int`. |
| `boolean(key; secret = false)` / `boolean(key, default; secret = false)` | `bool`. |
| `port(key; secret = false)` / `port(key, default; secret = false)` | `uint16` 0..65535. |
| `oneOf(key, allowed; secret = false)` / con `default` | `string` dentro de `allowed`. |
| `finish(builder)` | Congela el contrato. Errores de programa abortan aquí. |
| `validate(contract, env)` | Tipos, rangos, enums, requeridas y claves de archivo sobrantes. |
| `loadEnv(paths, contract)` | `readEnv` + `validate` + `applyEnv`; devuelve `CheckedEnv`. |
| `loadEnv(path, contract)` | Igual, con una sola ruta. |
| `example(contract)` | Genera el texto determinista de `.env.example`. |
| `checked[key]` | Valor `T` ya validado; sin `Result`. |

## Avanzado / interno

`ParsedEntry`, `parseEntries`, `resolveEntries`, `parseKeys`, `originOf`,
`parseIntValue`, `parseBoolValue`, `parsePortValue`, `validKey`,
`LoamMaxBytes`, `LoamMaxKey`, `addProcessEntry`, `addFileEntry`,
`addLoadedFile` y `recordFileKey` están exportados para tests y para el
schema. Una app normal no los necesita.

## Errores

Todos los errores esperados son valores:

- Core: `Result[T, EnvError]` en getters; `Result[Env, seq[EnvError]]` en
  `parseEnv`/`readEnv`/`loadEnv`; `seq[EnvError]` en `validate`/`validateFile`.
- Schema: `Result[CheckedEnv, seq[EnvError]]` en `loadEnv`.
- `EnvError.$` es seguro: archivo, línea, clave y motivo; nunca el valor.