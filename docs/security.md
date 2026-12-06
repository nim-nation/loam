# Seguridad

Un `.env` contiene secretos. Loam no los imprime, no los registra y no los
mete en mensajes de error. Eso no reemplaza las reglas del proyecto:

## Reglas del proyecto

- `.env` va en `.gitignore`; `.env.example` se versiona sin secretos.
- `chmod 600 .env` en la máquina de desarrollo.
- Los secretos de producción viven en el gestor de secretos o en el entorno
  del servicio, no en un archivo versionado.
- No se commitea `.env.local`, `.env.<modo>` ni `.env.<modo>.local` si tienen
  valores reales.

## Qué hace loam

- `Env` **no tiene `# Seguridad

Un `.env` contiene secretos. Loam no los imprime, no los registra y no los
mete en mensajes de error. Eso no reemplaza las reglas del proyecto:

## Reglas del proyecto

- `.env` va en `.gitignore`; `.env.example` se versiona sin secretos.
- `chmod 600 .env` en la máquina de desarrollo.
- Los secretos de producción viven en el gestor de secretos o en el entorno
  del servicio, no en un archivo versionado.
- No se commitea `.env.local`, `.env.<modo>` ni `.env.<modo>.local` si tienen
  valores reales.

## Qué hace loam

**. `echo env` no compila; `repr(env)` muestra solo la
  cantidad de claves. Para depurar las claves se imprime `keys(env)`, nunca
  los valores.
- `Contract`, `SchemaBuilder`, `CheckedEnv` y `ParsedEntry` también tienen
  `repr` seguro; no imprimen defaults ni valores.
- Límite de `std/repr`: el `repr` de un **contenedor** (`@[env]`, un tuple u
  objeto que guarde un `Env`) hace un volcado de campos y puede saltarse el
  `repr` seguro del elemento. No pongas `Env`, `Contract`, `CheckedEnv` ni
  `ParsedEntry` en contenedores de debug.
- `EnvError` incluye archivo, línea, clave y un motivo seguro. No incluye el
  valor ni la línea cruda.
- Un error de sintaxis en una línea con `DATABASE_URL` no puede filtrar la URL.
- Un entero, booleano, puerto o enum inválido reporta el tipo esperado, no el
  contenido.
- No hay `$(comando)` ni evaluación de shell. Un `$(...)` es texto literal.
- `$VAR` suelto es literal; solo `${VAR}` interpola. Eso evita que un `$` en
  un password o una URL se interprete por accidente.
- Los archivos se leen completos y se validan antes de `putEnv`; un error no
  deja el proceso a medio configurar.
- `.env` no se carga automáticamente. La app decide cuándo y desde qué ruta.
- `envFiles` no lee variables de modo; no hay magia de `APP_ENV`/`NODE_ENV`.

## `secret = true` en `loam/schema`

Una clave marcada como secreta:

- se imprime vacía en `example(contract)`;
- no muestra su default en el comentario del ejemplo;
- no aparece en los errores con su valor.

No vuelve invisible el valor: `CheckedEnv[key]` lo devuelve, y un `$Config`
escrito a mano podría imprimirlo. Regla: no definas `$` para un `Config` que
contenga secretos y no loguees el `Config` completo.

## Interpolación y secretos

`${SECRET}` copia el secreto a otra clave. Eso es útil para construir una URL,
pero significa que el secreto ahora está en dos lugares. Si una de esas claves
se imprime o se envía, el secreto se filtra. Tratá las claves derivadas como
secretos también.

## Límites

- Archivo máximo: 1 MiB.
- Clave máxima: 128 bytes.
- NUL rechazado.
- Sin anidamiento en defaults de interpolación.
- Sin comandos, sin YAML, sin `$VAR` suelto.

## Si algo falla

Los errores se reportan como valores (`Result`/`seq[EnvError]`). En el boot:

```nim
case loadEnv(".env")
of Ok(env):
  discard
of Err(errors):
  for e in errors:
    echo "env: ", e   # seguro: no incluye valores
  quit 1
```

No conviertas un error de configuración en un 500 por request. La configuración
se valida al arrancar.