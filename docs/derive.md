# `loam/derive` — siguiente paso, prioridad media

**Estado:** no implementado. **Prioridad:** media. **Orden:** después de
estabilizar `loam/schema`, nunca antes.

`loam/derive` es azúcar sobre el contrato, no una segunda validación. El macro
lee un tipo `Config`, construye el mismo `Contract` que se escribiría a mano y
usa `loadEnv(paths, contract)` para validar. Después asigna los campos.

## API objetivo

```nim
type
  Config = object
    databaseUrl: string
    port: uint16 = 8080
    bodyLimit: int = 1024 * 1024
    debug: bool = false

let loaded = loadConfig[Config](envFiles("development"))
case loaded
of Ok(cfg):
  # cfg.databaseUrl, cfg.port, cfg.bodyLimit, cfg.debug
  discard
of Err(errors):
  for e in errors: echo "env: ", e
  quit 1
```

## Qué haría el macro

1. Recorrer los campos del `object`.
2. Mapear `camelCase` → `SCREAMING_SNAKE`:
   - `databaseUrl` → `DATABASE_URL`
   - `bodyLimit` → `BODY_LIMIT`
3. Inferir el tipo:
   - `string` → `text`
   - `int` → `integer`
   - `bool` → `boolean`
   - `uint16` → `port`
4. Tratar un campo con inicializador como opcional (default) y uno sin
   inicializador como requerido.
5. Construir el `Contract` y delegar en `loadEnv(paths, contract)`.
6. Asignar los valores tipados al `Config` y devolver
   `Result[Config, seq[EnvError]]`.

## Lo que necesita resolver antes de existir

- **Nombres explícitos.** La convención cubre el 90%, pero
  `DATABASE_URL`/`databaseUrl` no siempre alcanza. Hace falta una forma de
  declarar el nombre real, por ejemplo un bloque auxiliar o un pragma por
  campo si Nimony 0.6.5 lo soporta.
- **Secretos.** `secret = true` no se puede inferir del tipo. Sin un pragma o
  una lista aparte, `DATABASE_URL` no se marcaría como secreta.
- **Restricciones.** `min`, `max`, `oneOf`, `nonEmpty` no se deducen del tipo.
  El macro puede aceptar un bloque de opciones por campo, o limitarse a
  tipos + defaults y dejar las restricciones al contrato manual.
- **Defaults desde el AST.** Hay que leer el inicializador del campo
  (`port: uint16 = 8080`) y convertirlo a texto para el `SchemaSpec`. Si el
  toolchain no lo expone de forma estable, el macro no puede inferir defaults.
- **`$Config` y secretos.** Nimony no deriva `$` automáticamente, pero el
  usuario puede escribirlo. La documentación tiene que repetir que `secret`
  protege errores y ejemplos, no un `$` manual.
- **Errores de macro.** Un campo no soportado (`seq[string]`, `float`,
  `Option[T]`) debe ser un error de compilación claro, no un fallback
  silencioso.

## Estrategia recomendada

1. Implementar primero un caso acotado: `string`, `int`, `bool`, `uint16`,
   campos con y sin default, convención `camelCase` → `SCREAMING_SNAKE`.
2. Añadir un mecanismo explícito de rename/secret/restricciones solo cuando
   haya un caso real que lo pida.
3. Si Nimony 0.6.5 no permite leer pragmas o inicializadores del AST de forma
   estable, dejar el macro en pausa y documentar el contrato manual como el
   camino canónico. No inventar un DSL de archivo para esquivar el problema.

## Criterio de aceptación

- `loadConfig[Config]` produce exactamente el mismo `Contract` que la versión
  manual para el caso soportado.
- Los errores son los mismos `EnvError` de `loam/schema`, con la misma
  ausencia de valores.
- `example(contract)` se puede generar desde el `Config`.
- Tests de: requerido faltante, default, tipo inválido, secreto, campo no
  soportado (falla de compilación esperada).
- La documentación deja claro que `loam/derive` no reemplaza a
  `loam/schema`; lo consume.

## Por qué no está en v1

El contrato runtime ya resuelve el problema de zod (declarar, validar, fallar
con todas las claves). El macro agrega ergonomía, pero también magia de
nombres, defaults desde el AST y superficie de error de compilación. Primero
se estabiliza el contrato; después se agrega azúcar con casos reales.