# `loam/schema` — el contrato opt-in

`loam/schema` declara una sola vez qué claves existen, de qué tipo, con qué
defaults y restricciones. Después valida todas juntas y devuelve una vista
tipada. Es el equivalente a un schema de zod, sin excepciones y sin macro.

El core (`import loam`) sigue siendo usable solo. `import loam/schema` agrega
el contrato; `loam` no importa `loam/schema`.

## El contrato vive en un módulo Nimony

```nim
# config/env.nim
import loam/schema

var builder = newSchema()

let databaseUrl* = builder.text("DATABASE_URL", secret = true, nonEmpty = true)
let port*        = builder.port("STRATUS_PORT", default = 8080'u16)
let bodyLimit*   = builder.integer("STRATUS_BODY_LIMIT",
                                   default = 1024 * 1024, min = 1)
let debug*       = builder.boolean("DEBUG", default = false)
let appEnv*      = builder.oneOf("APP_ENV",
                                 @["development", "test", "production"],
                                 default = "development")

let contract* = builder.finish()
```

`finish()` congela el contrato. Una clave inválida, duplicada, un default que
no parsea o un default fuera de rango abortan en el boot: son errores de
programa, no de configuración.

## Boot

```nim
import std/syncio
import loam
import loam/schema
import config/env

type Config = object
  databaseUrl: string
  port: uint16
  bodyLimit: int
  debug: bool
  appEnv: string

let loaded = loadEnv(envFiles("development"), contract)
case loaded
of Ok(env):
  let cfg = Config(
    databaseUrl: env[databaseUrl],
    port:        env[port],
    bodyLimit:   env[bodyLimit],
    debug:       env[debug],
    appEnv:      env[appEnv])
  # cfg tiene valores planos; los handlers no reciben el Env
of Err(errors):
  for e in errors: echo "env: ", e
  quit 1
```

`loadEnv(paths, contract)` hace `readEnv` → `validate` → `applyEnv`. Si el
contrato falla, el proceso no se muta.

## Claves tipadas

Cada builder devuelve un `EnvKey[T]`:

| Builder | Devuelve | Ejemplo |
|---|---|---|
| `text(key)` / `text(key, default)` | `EnvKey[string]` | `env[key]` → `string` |
| `integer(key, min =, max =)` / con `default` | `EnvKey[int]` | `env[key]` → `int` |
| `boolean(key)` / con `default` | `EnvKey[bool]` | `env[key]` → `bool` |
| `port(key)` / con `default` | `EnvKey[uint16]` | `env[key]` → `uint16` |
| `oneOf(key, @[...])` / con `default` | `EnvKey[string]` | valor validado |

Después de `Ok`, `env[key]` no devuelve `Result`: el contrato ya validó
presencia, tipo y restricciones. Un typo en el nombre no compila porque la
clave es un valor, no un string suelto.

## Qué valida

- Clave requerida ausente → `eeMissingKey`.
- Clave presente con tipo inválido → `eeInvalidValue`.
- Entero fuera de `min..max` → `eeInvalidValue`.
- Puerto fuera de `0..65535` → `eeInvalidValue`.
- `oneOf` con valor no permitido → `eeInvalidValue`.
- Texto `nonEmpty` vacío → `eeInvalidValue`.
- Clave de archivo que no está en el contrato → `eeUnexpectedKey`.
- Claves que solo están en el proceso se ignoran: CI y producción pueden
  aportar secretos sin declararlos en el archivo.

Los errores se juntan todos, en orden de contrato y luego de archivo. Nunca
incluyen el valor.

## Defaults

Un default se usa si la clave falta. No se inyecta en el entorno del proceso:
`CheckedEnv[key]` lo devuelve, pero `getEnv(key)` no lo ve. Si una librería
necesita el valor, la app se lo pasa explícitamente.

## `.env.example` generado

```nim
echo example(contract)
```

Produce algo como:

```dotenv
# DATABASE_URL - text, required, non-empty, secret
DATABASE_URL=
# STRATUS_PORT - port, default 8080
STRATUS_PORT=8080
# STRATUS_BODY_LIMIT - integer, default 1048576, >= 1
STRATUS_BODY_LIMIT=1048576
# DEBUG - boolean, default false
DEBUG=false
# APP_ENV - one of development|test|production, default development
APP_ENV=development
```

Es determinista. Para escribirlo:

```nim
import std/syncio
writeFile(".env.example", example(contract))
```

En CI se puede comparar con el `.env.example` commiteado y fallar si difiere.
Las claves secretas siempre se imprimen vacías, incluso si tienen un default.

## Cuándo usar core y cuándo schema

| Situación | Usar |
|---|---|
| Dos o tres claves simples | core (`loadEnv` + getters) |
| Varias claves, tipos, rangos, enums | `loam/schema` |
| Una librería que lee el proceso | core, getters sueltos |
| Un `.env.example` que debe ser contrato | `loam/schema` + `example` |
| Querés `Config` plano sin claves | `loam/derive` (futuro, prioridad media) |

## Mapa desde zod

| zod | loam/schema |
|---|---|
| `z.object({...})` | `newSchema()` + builders |
| `z.coerce.number().int().min(1)` | `builder.integer("X", min = 1)` |
| `.default(8080)` | `default = 8080` |
| `z.enum([...])` | `builder.oneOf("X", @[...])` |
| `.parse(process.env)` | `loadEnv(paths, contract)` |
| `safeParse` | `Result[CheckedEnv, seq[EnvError]]` |
| `ZodError.issues` | `seq[EnvError]` |
| `.superRefine` | validación cruzada en la app, no en v1 |
| `.transform` | getters/parseo de la app, no en v1 |

## Límites de v1

- Sin `url`, `regex` ni validaciones cruzadas.
- Sin `Option[T]`: una clave es requerida o tiene default.
- Sin anidamiento de defaults (`${A:-${B}}` no se soporta).
- `secret` protege errores y ejemplos, no un `$Config` escrito a mano.