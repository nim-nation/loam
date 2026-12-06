# loam

Carga explícita de `.env` para Nimony 0.6.5, con una sola gramática, errores
como valores y acceso tipado.

`loam` es una hoja: solo conoce `std`. No importa `vessel`, `stratus`,
`siphon`, `anchor`, `helm` ni `breeze`, y nunca lee `.env` por su cuenta. La
aplicación decide cuándo y desde qué ruta cargar.

- **Core:** parser, interpolación, `Env`, getters tipados y validación contra
  `.env.example`.
- **`loam/schema` (opt-in):** contrato declarado una vez, claves tipadas,
  defaults, rangos, enums, secretos y `.env.example` generado.
- **`loam/derive` (futuro, prioridad media):** `loadConfig[Config](env)` como
  azúcar sobre el schema. Ver [docs/derive.md](docs/derive.md).

Estado: **0.2.0** (core + schema). El contrato manual es el camino canónico;
el macro de `Config` no está implementado.

## Layout

```text
src/loam.nim          umbrella: errors + values + parse + load
src/loam/errors.nim   EnvError, kinds, safe $ (never the value)
src/loam/values.nim   Env, entries, typed getters, require, origins
src/loam/parse.nim    grammar G1-G20, interpolation I1-I9, validate
src/loam/load.nim     processEnv, readEnv, applyEnv, loadEnv, envFiles
src/loam/schema.nim   opt-in contract, EnvKey[T], CheckedEnv, example
```

`import loam` does not pull `loam/schema`. The core is std-only; `schema`
imports the core.
## Quick start: core

```nim
import std/[syncio, result]
import loam

case loadEnv(".env")
of Ok(env):
  let port = env.getPort("PORT", 8080'u16).get(8080'u16)
  let debug = env.getBool("DEBUG", false).get(false)
  let db = env.getString("DATABASE_URL")
  # db es Result: se decide en la app si falta o no
of Err(errors):
  for e in errors: echo "env: ", e
  quit 1
```

Los getters devuelven `Result`; el default se usa si la clave falta, pero un
valor presente e inválido sigue siendo error. `require` exige presencia y
valor no vacío. `.get(default)` es cómodo para un valor opcional; para una
clave requerida usá `case`, o `loam/boot` en el arranque de un ejecutable,
para no esconder un valor inválido.

## Quick start: contrato

```nim
# config/env.nim
import loam/schema

var builder = newSchema()
let portKey = builder.port("PORT", default = 8080'u16)
let debugKey = builder.boolean("DEBUG", default = false)
let dbKey = builder.text("DATABASE_URL", secret = true, nonEmpty = true)
let contract = builder.finish()
```

```nim
# main.nim
import std/syncio
import loam
import loam/schema
import config/env

case loadEnv(envFiles("development"), contract)
of Ok(env):
  let port = env[portKey]    # uint16
  let debug = env[debugKey]  # bool
  let db = env[dbKey]        # string
of Err(errors):
  for e in errors: echo "env: ", e
  quit 1
```

Después de `Ok`, `env[key]` es total. El contrato valida todo junto y recién
después aplica el entorno; si falla, el proceso no se muta.

## Precedencia

```text
entorno del proceso
  > último archivo de la lista
    > archivo anterior
      > default del getter o del contrato
```

El entorno real siempre gana. No hay `override`: para forzar un valor se cambia
el shell o el servicio. `loadEnv` mergea todos los archivos antes de hacer
`putEnv`, y solo rellena claves que el proceso no define.

```nim
loadEnv(".env")
loadEnv(@[".env", ".env.local"])
loadEnv(envFiles("development"))
# .env, .env.development, .env.local, .env.development.local
```

`envFiles(mode)` devuelve nombres; no lee `APP_ENV` ni `NODE_ENV`. Un archivo
ausente no es error; una clave requerida ausente sí.

## Gramática

Una sola gramática, estricta y documentada:
[docs/grammar.md](docs/grammar.md). Resumen:

- `KEY=VALUE`, `export` opcional, comentarios completos y `#` inline solo tras
  espacio.
- Comillas simples literales; dobles con `\\`, `\"`, `\n`, `\r`, `\t`, `\$`;
  multilínea en ambas.
- Sin YAML `KEY: VALUE`, sin claves solas, sin `=valor`.
- Duplicado en el mismo archivo: error. Entre archivos: overlay.
- Interpolación solo `${VAR}` y `${VAR:-default}`. `$VAR` suelto y `$(cmd)` son
  literales. Variable ausente sin default: error.
- BOM inicial eliminado, CRLF aceptado, NUL rechazado, límite de 1 MiB.

## Validación contra `.env.example`

Sin contrato:

```nim
let problems = validateFile(env, ".env.example")
if problems.len > 0:
  for p in problems: echo "env: ", p
  quit 1
```

Toda clave del ejemplo debe existir; toda clave de archivo debe estar en el
ejemplo. Las claves que solo están en el proceso se ignoran. El valor del
ejemplo no se compara.

Con `loam/schema`, el contrato reemplaza al ejemplo como fuente de verdad y
`example(contract)` genera el `.env.example` determinista:

```nim
echo example(contract)
```

## Seguridad

- `Env` no tiene `# loam

Carga explícita de `.env` para Nimony 0.6.5, con una sola gramática, errores
como valores y acceso tipado.

`loam` es una hoja: solo conoce `std`. No importa `vessel`, `stratus`,
`siphon`, `anchor`, `helm` ni `breeze`, y nunca lee `.env` por su cuenta. La
aplicación decide cuándo y desde qué ruta cargar.

- **Core:** parser, interpolación, `Env`, getters tipados y validación contra
  `.env.example`.
- **`loam/schema` (opt-in):** contrato declarado una vez, claves tipadas,
  defaults, rangos, enums, secretos y `.env.example` generado.
- **`loam/derive` (futuro, prioridad media):** `loadConfig[Config](env)` como
  azúcar sobre el schema. Ver [docs/derive.md](docs/derive.md).

Estado: **0.2.0** (core + schema). El contrato manual es el camino canónico;
el macro de `Config` no está implementado.

## Layout

```text
src/loam.nim          umbrella: errors + values + parse + load
src/loam/errors.nim   EnvError, kinds, safe $ (never the value)
src/loam/values.nim   Env, entries, typed getters, require, origins
src/loam/parse.nim    grammar G1-G20, interpolation I1-I9, validate
src/loam/load.nim     processEnv, readEnv, applyEnv, loadEnv, envFiles
src/loam/schema.nim   opt-in contract, EnvKey[T], CheckedEnv, example
```

`import loam` does not pull `loam/schema`. The core is std-only; `schema`
imports the core.
## Quick start: core

```nim
import std/[syncio, result]
import loam

case loadEnv(".env")
of Ok(env):
  let port = env.getPort("PORT", 8080'u16).get(8080'u16)
  let debug = env.getBool("DEBUG", false).get(false)
  let db = env.getString("DATABASE_URL")
  # db es Result: se decide en la app si falta o no
of Err(errors):
  for e in errors: echo "env: ", e
  quit 1
```

Los getters devuelven `Result`; el default se usa si la clave falta, pero un
valor presente e inválido sigue siendo error. `require` exige presencia y
valor no vacío. `.get(default)` es cómodo para un valor opcional; para una
clave requerida usá `case`, o `loam/boot` en el arranque de un ejecutable,
para no esconder un valor inválido.

## Quick start: contrato

```nim
# config/env.nim
import loam/schema

var builder = newSchema()
let portKey = builder.port("PORT", default = 8080'u16)
let debugKey = builder.boolean("DEBUG", default = false)
let dbKey = builder.text("DATABASE_URL", secret = true, nonEmpty = true)
let contract = builder.finish()
```

```nim
# main.nim
import std/syncio
import loam
import loam/schema
import config/env

case loadEnv(envFiles("development"), contract)
of Ok(env):
  let port = env[portKey]    # uint16
  let debug = env[debugKey]  # bool
  let db = env[dbKey]        # string
of Err(errors):
  for e in errors: echo "env: ", e
  quit 1
```

Después de `Ok`, `env[key]` es total. El contrato valida todo junto y recién
después aplica el entorno; si falla, el proceso no se muta.

## Precedencia

```text
entorno del proceso
  > último archivo de la lista
    > archivo anterior
      > default del getter o del contrato
```

El entorno real siempre gana. No hay `override`: para forzar un valor se cambia
el shell o el servicio. `loadEnv` mergea todos los archivos antes de hacer
`putEnv`, y solo rellena claves que el proceso no define.

```nim
loadEnv(".env")
loadEnv(@[".env", ".env.local"])
loadEnv(envFiles("development"))
# .env, .env.development, .env.local, .env.development.local
```

`envFiles(mode)` devuelve nombres; no lee `APP_ENV` ni `NODE_ENV`. Un archivo
ausente no es error; una clave requerida ausente sí.

## Gramática

Una sola gramática, estricta y documentada:
[docs/grammar.md](docs/grammar.md). Resumen:

- `KEY=VALUE`, `export` opcional, comentarios completos y `#` inline solo tras
  espacio.
- Comillas simples literales; dobles con `\\`, `\"`, `\n`, `\r`, `\t`, `\$`;
  multilínea en ambas.
- Sin YAML `KEY: VALUE`, sin claves solas, sin `=valor`.
- Duplicado en el mismo archivo: error. Entre archivos: overlay.
- Interpolación solo `${VAR}` y `${VAR:-default}`. `$VAR` suelto y `$(cmd)` son
  literales. Variable ausente sin default: error.
- BOM inicial eliminado, CRLF aceptado, NUL rechazado, límite de 1 MiB.

## Validación contra `.env.example`

Sin contrato:

```nim
let problems = validateFile(env, ".env.example")
if problems.len > 0:
  for p in problems: echo "env: ", p
  quit 1
```

Toda clave del ejemplo debe existir; toda clave de archivo debe estar en el
ejemplo. Las claves que solo están en el proceso se ignoran. El valor del
ejemplo no se compara.

Con `loam/schema`, el contrato reemplaza al ejemplo como fuente de verdad y
`example(contract)` genera el `.env.example` determinista:

```nim
echo example(contract)
```

## Seguridad

: `echo env` no compila. `repr(env)` muestra solo la
  cantidad de claves; para las claves se usa `keys(env)`.
- `EnvError` incluye archivo, línea, clave y motivo; nunca el valor.
- No hay `$(comando)`, ni `$VAR` suelto, ni YAML.
- `secret = true` oculta el valor en errores y en el ejemplo generado.
- `.env` va en `.gitignore`; `.env.example` se versiona sin secretos.
- Cargá `.env` antes de arrancar threads: `std/envvars` usa caché
  thread-local.

Ver [docs/security.md](docs/security.md).

## Documentación

- [API](docs/api.md): tipos, procs, getters y schema.
- [Gramática](docs/grammar.md): reglas G1–G20 e I1–I9, válidos y anti-ejemplos.
- [Precedencia y carga](docs/precedence.md): matriz, atomicidad, hilos.
- [Seguridad](docs/security.md): secretos, errores, límites.
- [Schema](docs/schema.md): contrato, claves tipadas, `.env.example`, zod.
- [Comparación](docs/comparison.md): qué hace cada ecosistema y qué eligió loam.
- [Derive](docs/derive.md): siguiente paso, prioridad media, después del schema.
- [Roadmap](docs/roadmap.md): versiones y pendientes.

## Tests

```sh
cd loam
NIMONY=$HOME/Scripts/nimony/bin/nimony ./ci/check.sh
```

`ci/check.sh` corre layering, cobertura de gramática, unit tests y compila el
ejemplo. Los tests cubren parser, interpolación, precedencia, carga atómica,
validación, schema y fugas de valores en errores.

## Cómo integrarlo en una app

Cargá `.env` una sola vez al arrancar, antes de crear el pool de `stratus` o
de que otro hilo lea entorno. Construí valores planos y pasalos; no leas
configuración dentro de un handler.

```nim
import std/syncio
import loam/boot
import stratus

let configEnv = loadOrExit(@["config/.env"])
let port = configEnv.getPort("PORT", 8080'u16).valueOrExit()
var cfg = defaultConfig(port)
run(app, cfg)
```

`loam/boot` es opt-in: `import loam` sigue devolviendo errores como valores.
Una librería no debe importarlo; el `quit` es decisión del ejecutable. En
`loam/boot`, `loadOrExit` carga una vez y `valueOrExit` desenvuelve un getter
del arranque. No los uses por request.

- En `stratus`, los ejemplos usan `examples/common/env.nim`; el kernel no
  importa `loam`.
- En `helm`, el ejemplo carga `.env` antes de `devKeys()`; `anchor/keys`
  sigue leyendo el proceso con `std/envvars`.
- Con `loam/schema`, el contrato valida **antes** de aplicar y `env[key]` es
  total después de `Ok`.
- No cargues `.env` por request, ni desde un worker, ni dentro de un handler.
- `readEnv` sirve para inspeccionar sin mutar; `loadEnv` es el camino canónico
  de una app; `parseEnv` es el parser puro para tests.

## Ejemplos

- `examples/core`: core-only, getters tipados y `validateFile` contra
  `.env.example`.
- `examples/app`: contrato con `loam/schema`, claves tipadas y defaults.

```sh
cd loam
cp examples/core/.env.example examples/core/.env
nimony c -r examples/core/main.nim

cp examples/app/.env.example examples/app/.env
nimony c -r examples/app/main.nim
```
## Relación con el stack

`loam` es una hoja independiente. `stratus` y `helm` la usan solo en sus
ejemplos, no en el kernel ni en las librerías: `defaultConfig` sigue puro y
`anchor/keys` sigue leyendo el proceso con `std/envvars`. La app carga `.env`
al arrancar y el resto del stack lo ve por `putEnv`.