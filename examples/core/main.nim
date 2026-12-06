## Core-only application: load, typed getters and validateFile.
##
##   cp examples/core/.env.example examples/core/.env
##   nimony c -r examples/core/main.nim
##
## This shows the minimal path when a full contract is overkill.

import std/[syncio, result]
import loam

proc loadOrExit(paths: seq[string]): Env =
  case loadEnv(paths)
  of Ok(e): result = e
  of Err(errors):
    for e in errors: echo "env: ", $e
    quit 1

proc valueOrExit[T](r: Result[T, EnvError]): T =
  case r
  of Ok(v): result = v
  of Err(e):
    echo "env: ", $e
    quit 1

proc main() {.raises.} =
  let env = loadOrExit(@["examples/core/.env"])
  let problems = validateFile(env, "examples/core/.env.example")
  if problems.len > 0:
    for e in problems: echo "env: ", $e
    quit 1

  let name = env.require("CORE_NAME").valueOrExit()
  let port = env.getPort("CORE_PORT", 8080'u16).valueOrExit()
  let debug = env.getBool("CORE_DEBUG", false).valueOrExit()
  var suffix = ""
  if debug:
    suffix = " (debug)"
  echo name & " on " & $port & suffix

try: main()
except: echo "core example failed"