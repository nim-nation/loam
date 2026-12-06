import std/[syncio, result, assertions, envvars]
import loam
import ./harness

proc mustEnv(text: string): Env =
  case parseEnv(text)
  of Ok(e): result = e
  of Err(es): raiseAssert("parse failed: " & $es[0])

proc hasKind(es: seq[EnvError]; kind: EnvErrorKind): bool =
  var i = 0
  while i < es.len:
    if es[i].kind == kind: return true
    inc i
  result = false

let configEnv = mustEnv("A=1\nB=2\n")
let problems = validate(configEnv, "A=\nC=\n")
check(hasKind(problems, eeMissingKey), "validate missing key")
check(hasKind(problems, eeUnexpectedKey), "validate unexpected key")

let dup = validate(configEnv, "A=1\nA=2\n")
check(hasKind(dup, eeDuplicateKey), "validate reports an example parse error")

let onlyA = mustEnv("A=1\n")
let noResolve = validate(onlyA, "A=${MISSING}\n")
check(noResolve.len == 0, "validate does not resolve interpolation")

try: putEnv("LOAM_V_PROC", "x")
except: discard
let penv = processEnv()
let procOnly = validate(penv, "LOAM_V_PROC=\n")
check(procOnly.len == 0, "process-only keys are ignored")
try: delEnv("LOAM_V_PROC")
except: discard

finish()