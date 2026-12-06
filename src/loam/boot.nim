## loam/boot - process-exit policy for a program's boot.
##
## `import loam` keeps errors as values. This opt-in module adds the other
## half of a boot path for executables: load the `.env`, print every safe
## `EnvError`, and stop with a non-zero status when something is missing or
## invalid. It is application policy, not a library primitive.
##
##   import loam/boot
##
##   let configEnv = loadOrExit(@["config/.env"])
##   let port = configEnv.getPort("PORT", 8080'u16).valueOrExit()
##
## A library must not import this module: a failure that ends the process is
## the executable's decision. Use the getters only on the boot path, never
## per request.

import std/[syncio, result]
import loam

export loam

proc failEnv*(errors: seq[EnvError]) {.noreturn.} =
  ## Print every safe `EnvError` and exit with status 1. `EnvError` never
  ## carries values or raw lines, so the message is safe to show.
  for e in errors:
    echo "env: ", $e
  quit 1

proc loadOrExit*(paths: seq[string]): Env =
  ## Read and apply `paths` exactly like `loadEnv`. On any parse, IO or
  ## duplicate error, print the errors and exit. The process environment is
  ## only mutated when the whole load succeeds.
  case loadEnv(paths)
  of Ok(env): result = env
  of Err(errors): failEnv(errors)

proc valueOrExit*[T](r: Result[T, EnvError]): T =
  ## Return the value or print the safe `EnvError` and exit with status 1.
  ## Intended for the boot path; a request or a library should handle the
  ## `Result` instead.
  case r
  of Ok(v): result = v
  of Err(e):
    echo "env: ", $e
    quit 1