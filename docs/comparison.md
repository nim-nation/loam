# Comparación y decisiones

No hay un estándar de `.env`. Los ecosistemas difieren en precedencia,
comentarios, comillas, multilínea, interpolación, duplicados y archivos
faltantes. Loam elige una gramática y la documenta en `docs/grammar.md`.

## Qué hace cada uno

| Tema | dotenv JS | Node `--env-file` | Bun | dotenvy (Rust) | godotenv (Go) | python-dotenv | Ruby dotenv | PHP phpdotenv | Deno `@std/dotenv` | loam |
|---|---|---|---|---|---|---|---|---|---|---|
| Proceso vs archivo | proceso gana | proceso gana | proceso gana | proceso gana (no-override) | proceso gana (`Load`) | proceso gana por defecto | proceso gana | inmutable por defecto | proceso gana | **proceso gana** |
| Archivos | primero gana | posteriores ganan | `.env` → modo → local → modo.local | primero gana | orden de llamada | primero gana | primero gana | orden de llamada | orden de llamada | **lista explícita; posteriores ganan** |
| Duplicado en un archivo | último gana | último gana | último gana | primero/last según modo | último gana | último gana | primero gana | último gana | último gana | **error** |
| Comentarios inline | cualquier `#` | ` #` | ` #` | ` #` | ` #` | espacio + `#` | espacio + `#` | espacio + `#` | ` #` | **espacio + `#`** |
| Comillas simples | literales | literales | literales | literales | literales | literales | literales | literales | literales | **literales** |
| Comillas dobles | escapes + multilínea | escapes | escapes | escapes + multilínea | escapes | escapes + multilínea | escapes | escapes + multilínea | escapes | **escapes + multilínea** |
| `export` | aceptado | aceptado | aceptado | aceptado | aceptado | aceptado | aceptado | no | aceptado | **opcional** |
| YAML `KEY: VALUE` | no | no | no | no | sí | no | no | no | no | **no** |
| `${VAR}` | no (dotenv-expand) | no | sí | sí | opcional | sí | sí | sí | sí (con matices) | **sí** |
| `$VAR` suelto | no | no | sí | sí | opcional | sí | sí | no | depende | **no** |
| `${VAR:-default}` | no | no | sí | no | no | sí | sí | sí | parcial | **sí** |
| `$(comando)` | no | no | no | no | no | no | sí | no | no | **no** |
| Variable ausente | vacío | vacío | vacío | vacío | vacío | vacío | vacío | literal | vacío | **error** |
| Archivo faltante | silencio | error / `if-exists` | silencio | error | error | silencio | error | error | silencio | **silencio** |
| Validación de tipos | no | no | no | no | no | no | no | no | no | **core + schema** |
| `.env.example` | no | no | no | no | no | no | `require`/template | no | `examplePath` | **core validate + generado por schema** |
| Secretos en errores | posibles | posibles | posibles | posibles | posibles | posibles | posibles | posibles | posibles | **nunca** |
| Carga automática | import | flag | sí | no | no | find up | cwd | no | flag | **no** |
| Cifrado | dotenvx | no | no | no | no | no | no | no | no | **fuera de v1** |

## Decisiones y por qué

### El entorno real gana

Node, dotenv, Ruby y PHP coinciden. Es lo que hace que CI y producción manden
sobre un `.env` local. También mantiene los tests de stratus que exportan
`STRATUS_PORT=...` inline. Un `override` queda fuera de v1: menos semántica,
menos sorpresas.

### Archivos en orden, el posterior gana

Node documenta que los `--env-file` posteriores pisan a los anteriores. Bun
usa el mismo orden para sus capas. Ruby hace lo contrario (el primero gana).
Loam elige el modelo de Node/Bun porque es el que la gente espera al escribir
`loadEnv(envFiles("development"))`.

### Duplicado dentro de un archivo = error; entre archivos = overlay

Casi todos los parsers dejan ganar al último o al primero. Eso esconde un
error de edición. Loam distingue los dos casos: un duplicado en el mismo
archivo es un bug; que `.env.local` pise a `.env` es intencional.

### Sin YAML `KEY: VALUE`

godotenv lo acepta por compatibilidad. Crea ambigüedad con valores que
contienen `:` y no es necesario para `source .env`. Loam lo rechaza.

### Interpolación solo `${VAR}` y `${VAR:-default}`

`$VAR` suelto es cómodo hasta que un password o una URL contiene `$`. Las
comillas simples son la salida literal. `$(comando)` queda fuera: es ejecución
de shell escondida en un archivo de configuración.

### Variable ausente = error

POSIX expande a vacío; la mayoría de los loaders también. Eso convierte un
typo en una URL vacía que falla más tarde. Loam falla en el boot. Para permitir
vacío está `${VAR:-}`; para un default, `${VAR:-valor}`.

### Archivo ausente = silencio; clave requerida ausente = error

En producción no hay `.env`, y eso es normal. Lo que no es normal es que falte
una clave requerida. Esa separación la hacen `validate` para el core y el
contrato para `loam/schema`.

### Sin carga automática ni búsqueda hacia arriba

Bun carga solo; python-dotenv sube directorios. Es cómodo en desarrollo y
peligroso cuando el binario se ejecuta desde otro cwd. Loam pide una ruta
explícita; `envFiles(mode)` devuelve nombres, pero la app decide la lista y el
modo.

### Runtime, no compile-time

Rust tiene `dotenv!`; loam no. Un `.env` embebido en el binario queda viejo y
puede filtrar secretos en el artefacto. La configuración se lee al arrancar.

### Sin CLI en v1

Un `loam run` es una herramienta distinta. El paquete es una librería; la app
compilada es el CLI. Si aparece una necesidad real, va en un módulo/CLI aparte.

### Sin cifrado en v1

dotenvx resuelve el `.env` cifrado con gestión de claves. Es un problema
distinto (criptografía + rotación + CI) y merece su propio paquete o una
integración, no el parser.

### `loam/schema` opt-in, no core

El core sirve para dos claves y para librerías. El contrato agrega tipos,
rangos, enums, defaults, secretos y `.env.example`. Juntarlos obligaría a
todas las apps a pagar la superficie del schema.

### `loam/derive` es el siguiente paso, prioridad media

El macro `loadConfig[Config](env)` es azúcar sobre `loam/schema`. No va antes
de estabilizar el contrato; ver `docs/derive.md`.

## Referencias

- dotenv (JS): https://github.com/motdotla/dotenv
- Node `--env-file`: https://nodejs.org/api/cli.html#--env-fileconfig
- Bun `.env`: https://bun.sh/docs/runtime/env
- dotenvy (Rust): https://docs.rs/dotenvy
- godotenv (Go): https://github.com/joho/godotenv
- python-dotenv: https://github.com/theskumar/python-dotenv
- Ruby dotenv: https://github.com/bkeepers/dotenv
- PHP phpdotenv: https://github.com/vlucas/phpdotenv
- Deno `@std/dotenv`: https://jsr.io/@std/dotenv
- dotenvx: https://github.com/dotenvx/dotenvx