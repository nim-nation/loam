## Core-only application: load, typed getters and validateFile.
##
##   cp examples/core/.env.example examples/core/.env
##   nimony c -r examples/core/main.nim
##
## This shows the minimal path when a full contract is overkill. `loam/boot`
## is the opt-in half that turns a failed load into a process exit.

import std/syncio
import loam/boot

proc main() {.raises.} =
  let env = loadOrExit(@["examples/core/.env"])
  let problems = validateFile(env, "examples/core/.env.example")
  if problems.len > 0:
    failEnv(problems)

  let name = env.require("CORE_NAME").valueOrExit()
  let port = env.getPort("CORE_PORT", 8080'u16).valueOrExit()
  let debug = env.getBool("CORE_DEBUG", false).valueOrExit()
  var suffix = ""
  if debug:
    suffix = " (debug)"
  echo name & " on " & $port & suffix

try: main()
except: echo "core example failed"