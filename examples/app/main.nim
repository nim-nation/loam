## A tiny contract-first application.
##
##   cp examples/app/.env.example examples/app/.env
##   nimony c -r examples/app/main.nim
##
## The contract is the source of truth. `example(contract)` can regenerate
## .env.example; this app only shows the boot path.

import std/[syncio, result]
import loam
import loam/schema

type
  Config = object
    port: uint16
    debug: bool
    name: string

var builder = newSchema()
let portKey = builder.port("APP_PORT", default = 8080'u16)
let debugKey = builder.boolean("APP_DEBUG", default = false)
let nameKey = builder.text("APP_NAME", default = "loam")
let contract = builder.finish()

proc main() {.raises.} =
  case loadEnv(@["examples/app/.env"], contract)
  of Ok(env):
    let cfg = Config(port: env[portKey], debug: env[debugKey],
                     name: env[nameKey])
    var suffix = ""
    if cfg.debug:
      suffix = " (debug)"
    echo cfg.name & " on " & $cfg.port & suffix
  of Err(errors):
    for e in errors:
      echo "env: ", $e
    quit 1

try: main()
except: echo "loam example failed"