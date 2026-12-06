# Gramática de loam

Esta es la gramática normativa. Si el parser y este documento no coinciden,
el bug está en uno de los dos. Cada regla tiene un ID y un fixture en
`tests/test_grammar.nim` o `tests/test_interpolation.nim`; `ci/check_grammar.sh`
falla si una regla documentada no tiene test.

## Principios

- Una sola gramática. No hay modo "compatible" ni opciones que cambien el
  significado de una línea.
- Estricta: una línea que no se entiende es un error, no se ignora.
- Los errores nunca imprimen el valor. Un `DATABASE_URL` mal escrito no puede
  terminar en un log.
- El archivo se lee completo antes de tocar el entorno del proceso.

## Archivo

| ID | Regla |
|---|---|
| G1 | UTF-8 recomendado; los bytes se preservan. BOM inicial eliminado. Se aceptan LF y CRLF. Un NUL es error. |
| G13 | Límite de archivo: 1 MiB. Límite de clave: 128 bytes. Pasarse es error. |
| G16 | `\r\n` se normaliza a `\n`. Un `\r` suelto dentro de un valor se conserva como byte; en los extremos de un valor sin comillas lo recorta G7. |
| G17 | Valores Unicode permitidos. Claves ASCII. |
| G18 | El archivo puede no terminar en newline. |

## Líneas y asignaciones

| ID | Regla |
|---|---|
| G2 | Líneas vacías y líneas cuyo primer carácter no espacio es `#` se ignoran. |
| G3 | `export` opcional, seguido de espacio o tab y una clave. `exportFOO=1` es la clave `exportFOO`. |
| G4 | Clave: `[A-Za-z_][A-Za-z0-9_]*`. Case-sensitive. Sin puntos ni guiones. En Windows el SO puede plegar mayúsculas al leer el proceso; dentro de un archivo las claves se comparan exactas. |
| G5 | `KEY=VALUE`. Espacios y tabs alrededor de `=` se recortan. |
| G6 | `KEY=` es válido: valor vacío. |
| G12 | No se acepta `KEY: VALUE`, ni una clave sola, ni `=valor`. |
| G14 | `export` sin clave, clave inválida o línea basura: error. |
| G11 | La misma clave dos veces en el mismo archivo: error con archivo y línea. Entre archivos es overlay normal. |

## Valores

| ID | Regla |
|---|---|
| G7 | Sin comillas: se recorta el valor. `#` inicia un comentario inline solo si está precedido por espacio o tab. `KEY=value#x` vale `value#x`; `KEY=value #x` vale `value`; `KEY=#x` vale `#x`; `KEY= #x` vale vacío. No hay multilínea. |
| G8 | Comillas simples: todo literal, sin escapes, multilínea permitida. `#`, `$` y `\n` son caracteres normales. |
| G9 | Comillas dobles: escapes `\\`, `\"`, `\n`, `\r`, `\t`, `\$`. Multilínea permitida. Cualquier otro escape es error. |
| G10 | Después de la comilla de cierre solo espacio/tab y/o un comentario. Cualquier otra cosa es error. |
| G15 | Los espacios al inicio/fin solo se preservan dentro de comillas. |
| G19 | `\$` produce `$` literal y evita la interpolación, tanto sin comillas como entre comillas dobles. |

### Ejemplos válidos

```dotenv
# comentario
export DATABASE_URL=postgres://localhost/app
PORT=8080
EMPTY=
HASH=value#fragment
COMMENT=value # comentario
QUOTED="line one\nline two"
LITERAL='line one\nline two'
MULTI="line one
line two"
DOLLAR=pa\$\$word
```

### Anti-ejemplos

```dotenv
KEY: value          # G12: no es YAML
KEY                 # G12: falta =
=value              # G12: clave vacía
1KEY=1              # G4: la clave no empieza con letra/_
KEY-NAME=1          # G4: guion no permitido
KEY="x" junk        # G10: basura después de la comilla
KEY="bad\q"         # G9: escape desconocido
KEY=1
KEY=2               # G11: duplicado en el mismo archivo
```

## Interpolación

Se resuelve después de parsear y mergear los archivos. La base es el entorno
del proceso; si una clave no está ahí, se buscan las claves del merge de
archivos (referencias hacia adelante permitidas). Un valor que viene del
proceso es literal: no se vuelve a interpolar.

| ID | Regla |
|---|---|
| I1 | `${NAME}` se reemplaza por el valor de `NAME` (regla G4). |
| I2 | `${NAME:-default}` usa `default` si `NAME` falta o está vacío. El default es literal, sin anidamiento; el primer `}` cierra. |
| I3 | Las comillas simples no interpolan. |
| I4 | `$VAR` suelto queda literal. |
| I5 | `\$` produce `$` y evita la interpolación. |
| I6 | Resolución: proceso primero, luego el merge de archivos. Se permiten referencias hacia adelante. Un valor del proceso no se re-interpola. |
| I7 | `${NAME}` sin default y con `NAME` ausente: `eeMissingVar`. `${NAME:-}` produce vacío. |
| I8 | Ciclo o autorreferencia: `eeCycle` con la cadena de nombres, nunca con valores. |
| I9 | No hay `$(comando)`, `:?`, `:+` ni evaluación de shell. |

### Ejemplos

```dotenv
HOST=localhost
URL=http://${HOST}:8080
OPTIONAL=${MISSING:-default}
EMPTY=${MISSING:-}
LITERAL='${HOST}'
BARE=$HOST
ESCAPED=\$HOST
COMMAND=$(whoami)
```

- `URL` vale `http://localhost:8080` si `HOST` no está en el proceso.
- `OPTIONAL` vale `default`; `EMPTY` vale vacío.
- `LITERAL` vale `${HOST}`; `BARE` vale `$HOST`; `ESCAPED` vale `$HOST`.
- `COMMAND` vale literalmente `$(whoami)`.
- `MISSING` sin default es error.
- Un `#` precedido por espacio dentro de un valor sin comillas abre un
  comentario aunque esté dentro de `${...}`. Si el default necesita `#`, usá
  comillas dobles: `B="${MISSING:-a #b}"`.

## Seguridad de los errores

| ID | Regla |
|---|---|
| G20 | Ningún error incluye el valor de la línea. Incluye archivo, línea, clave y un motivo seguro. |

Un error de sintaxis en `DATABASE_URL=...` reporta la clave y "unterminated
quoted value", no la URL. Un entero inválido reporta la clave y "expected
integer", no el contenido.