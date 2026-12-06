# Precedencia y carga

## Orden

De mayor a menor prioridad:

```text
entorno del proceso
  > último archivo de la lista
    > archivo anterior
      > default del getter o del contrato
```

El entorno real siempre gana. No hay modo `override`: para forzar un valor se
cambia el shell, el servicio o el nombre de la variable. Esto mantiene los
tests, CI y producción por encima de cualquier `.env` accidental.

## Algoritmo

1. `processEnv()` toma una foto del entorno del proceso.
2. Se parsea cada archivo con la gramática de `docs/grammar.md`.
3. Se mergean los valores crudos: el archivo posterior pisa al anterior.
4. Se resuelve la interpolación contra el entorno del proceso y el merge de
   archivos. Las referencias hacia adelante están permitidas.
5. Si hay cualquier error de sintaxis, duplicado o interpolación, se devuelve
   `Err` y **no se toca el proceso**.
6. Se construye un `Env` efectivo: primero el proceso, luego las claves de
   archivo que el proceso no define.
7. `loadEnv` llama a `applyEnv`: hace `putEnv` solo de las claves de archivo
   que no existen en el proceso.

El paso 3 antes del 7 es importante. Cargar archivo por archivo y aplicar
`putEnv` incrementalmente haría ganar al primer archivo por la regla de "no
pisar el entorno". Mergear primero y aplicar una sola vez evita ese bug.

## Las tres capas

| Función | Lee archivos | Muta el proceso | Valida contrato |
|---|---:|---:|---:|
| `parseEnv(text)` | no | no | no |
| `readEnv(paths)` | sí | no | no |
| `loadEnv(paths)` | sí | sí | no |
| `loadEnv(paths, contract)` | sí | sí, después de validar | sí |

`readEnv` es la herramienta para tests y para inspeccionar sin efectos.
`loadEnv` es el camino canónico de una aplicación.

## Atomicidad

- Un error de parseo, duplicado o interpolación no aplica ninguna clave.
- Un error de contrato (`loam/schema`) tampoco aplica ninguna clave: se valida
  antes de `applyEnv`.
- Un error del sistema operativo en medio de `putEnv` puede dejar una
  actualización parcial; se devuelve `Err` con la clave que falló. Es la única
  excepción y está documentada.

## Defaults

Los defaults del core son del getter (`getPort("PORT", 8080)`): si la clave
falta, el getter devuelve el default. Los defaults del contrato son del
schema: `CheckedEnv[portKey]` devuelve el default si la clave falta.

En ningún caso el default se inyecta en el entorno del proceso. Una librería
que lea `getEnv("PORT")` no ve el default; la app debe pasarle el valor
explícito. Eso evita estado global sorprendente.

## Hilos y `std/envvars`

`std/envvars` guarda una caché del entorno en una variable **thread-local**.
Por eso:

- `loadEnv` debe correr antes de arrancar el pool de `stratus` o cualquier
  worker que lea entorno.
- No se debe llamar `loadEnv` desde un handler.
- `putEnv` no es una operación de runtime concurrente; es una operación de
  boot.

## Matriz rápida

| Proceso | `.env` | `.env.local` | Resultado |
|---|---|---|---|
| `PORT=9000` | `PORT=3000` | `PORT=4000` | `9000` |
| — | `PORT=3000` | `PORT=4000` | `4000` |
| — | `PORT=3000` | — | `3000` |
| — | — | — | default del getter/contrato |
| `A=proc` | `B=${A}` | — | `B=proc` |
| — | `A=file` | `B=${A}` | `B=file` |

## Descubrimiento

No hay búsqueda automática hacia arriba. `loadEnv(".env")` es relativo al
current working directory. `envFiles(mode)` devuelve nombres, no carga nada:

```nim
loadEnv(envFiles("development"))
# .env, .env.development, .env.local, .env.development.local
```

El modo lo decide la app, explícitamente. `envFiles` no lee `APP_ENV` ni
`NODE_ENV`. Un modo con `/` o con caracteres fuera de `[A-Za-z0-9_-]` aborta:
es un error de programa, no una ruta de archivo. Un archivo ausente no es error; `validate` o el contrato reportan
las claves requeridas que falten.