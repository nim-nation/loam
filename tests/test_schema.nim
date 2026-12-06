import std/[syncio, result, assertions, envvars, strutils, repr]
import loam
import loam/schema
import ./harness

proc writeEnv(name, text: string): string =
  result = "nimcache/loam-schema-" & name & ".env"
  discard tryWriteFile(result, text)

proc clearKeys(keys: openArray[string]) =
  var i = 0
  while i < keys.len:
    try: delEnv(keys[i])
    except: discard
    inc i

proc hasKind(es: seq[EnvError]; kind: EnvErrorKind): bool =
  var i = 0
  while i < es.len:
    if es[i].kind == kind: return true
    inc i
  result = false

proc errorText(es: seq[EnvError]): string =
  result = ""
  var i = 0
  while i < es.len:
    if i > 0: result.add "; "
    result.add $es[i]
    inc i

let allKeys = ["LOAM_S_DB", "LOAM_S_PORT", "LOAM_S_BODY", "LOAM_S_DEBUG",
               "LOAM_S_MODE", "LOAM_S_EXTRA", "LOAM_S_SECRET_NUM",
               "LOAM_S_HIDDEN"]

var b = newSchema()
let db = b.text("LOAM_S_DB", secret = true, nonEmpty = true)
let port = b.port("LOAM_S_PORT", default = 8080'u16)
let body = b.integer("LOAM_S_BODY", default = 1024, min = 1, max = 4096)
let debug = b.boolean("LOAM_S_DEBUG", default = false)
let mode = b.oneOf("LOAM_S_MODE", @["dev", "test", "prod"], default = "dev")
let c = b.finish()

let ex = example(c)
check(ex.contains("LOAM_S_DB="), "example has secret key")
check(ex.contains("LOAM_S_PORT=8080"), "example has port default")
check(ex.contains("LOAM_S_BODY=1024"), "example has body default")
check(ex.contains("LOAM_S_DEBUG=false"), "example has bool default")
check(ex.contains("LOAM_S_MODE=dev"), "example has enum default")
check($db == "LOAM_S_DB", "EnvKey $ is the name")

let valid = writeEnv("valid",
  "LOAM_S_DB=secretvalue\nLOAM_S_PORT=9090\nLOAM_S_BODY=2048\n" &
  "LOAM_S_DEBUG=true\nLOAM_S_MODE=test\n")

clearKeys(allKeys)
case loadEnv(valid, c)
of Ok(e):
  eqStr(e[db], "secretvalue", "schema text")
  eqInt(int(e[port]), 9090, "schema port")
  eqInt(e[body], 2048, "schema integer")
  eqBool(e[debug], true, "schema boolean")
  eqStr(e[mode], "test", "schema oneOf")
  eqStr(getEnv("LOAM_S_PORT"), "9090", "loadEnv applies values")
  check(not repr(e).contains("secretvalue"), "CheckedEnv repr hides values")
of Err(es):
  check(false, "valid schema load failed: " & errorText(es))

# Defaults
let onlySecret = writeEnv("only-secret", "LOAM_S_DB=secretvalue\n")
clearKeys(allKeys)
case loadEnv(onlySecret, c)
of Ok(e2):
  eqInt(int(e2[port]), 8080, "default port")
  eqInt(e2[body], 1024, "default integer")
  eqBool(e2[debug], false, "default boolean")
  eqStr(e2[mode], "dev", "default oneOf")
  check(not existsEnv("LOAM_S_PORT"), "defaults are not injected into the process")
of Err(es):
  check(false, "defaults load failed: " & errorText(es))

# Missing required
let missing = writeEnv("missing", "LOAM_S_PORT=9090\n")
clearKeys(allKeys)
case loadEnv(missing, c)
of Ok(_): check(false, "missing required should fail")
of Err(es): check(hasKind(es, eeMissingKey), "missing required kind")

# Invalid integer and no value in the message
let badInt = writeEnv("bad-int",
  "LOAM_S_DB=secretvalue\nLOAM_S_BODY=TOP_SECRET_123\n")
clearKeys(allKeys)
case loadEnv(badInt, c)
of Ok(_): check(false, "bad integer should fail")
of Err(es):
  check(hasKind(es, eeInvalidValue), "bad integer kind")
  check(not errorText(es).contains("TOP_SECRET_123"), "bad integer hides value")

# Out of range
let badRange = writeEnv("bad-range",
  "LOAM_S_DB=secretvalue\nLOAM_S_BODY=9999\n")
clearKeys(allKeys)
case loadEnv(badRange, c)
of Ok(_): check(false, "out of range should fail")
of Err(es): check(hasKind(es, eeInvalidValue), "out of range kind")

# Invalid boolean
let badBool = writeEnv("bad-bool",
  "LOAM_S_DB=secretvalue\nLOAM_S_DEBUG=yes\n")
clearKeys(allKeys)
case loadEnv(badBool, c)
of Ok(_): check(false, "bad boolean should fail")
of Err(es):
  check(hasKind(es, eeInvalidValue), "bad boolean kind")
  check(not errorText(es).contains("yes"), "bad boolean hides value")

# Invalid port
let badPort = writeEnv("bad-port",
  "LOAM_S_DB=secretvalue\nLOAM_S_PORT=70000\n")
clearKeys(allKeys)
case loadEnv(badPort, c)
of Ok(_): check(false, "bad port should fail")
of Err(es):
  check(hasKind(es, eeInvalidValue), "bad port kind")
  check(not errorText(es).contains("70000"), "bad port hides value")

# Invalid enum
let badMode = writeEnv("bad-mode",
  "LOAM_S_DB=secretvalue\nLOAM_S_MODE=staging\n")
clearKeys(allKeys)
case loadEnv(badMode, c)
of Ok(_): check(false, "bad enum should fail")
of Err(es):
  check(hasKind(es, eeInvalidValue), "bad enum kind")
  check(not errorText(es).contains("staging"), "bad enum hides value")

# Unexpected key
let extra = writeEnv("extra",
  "LOAM_S_DB=secretvalue\nLOAM_S_EXTRA=1\n")
clearKeys(allKeys)
case loadEnv(extra, c)
of Ok(_): check(false, "extra key should fail")
of Err(es):
  check(hasKind(es, eeUnexpectedKey), "unexpected key kind")

# Process overrides the file and still validates
try: putEnv("LOAM_S_PORT", "7070")
except: discard
clearKeys(["LOAM_S_DB", "LOAM_S_BODY", "LOAM_S_DEBUG", "LOAM_S_MODE"])
case loadEnv(valid, c)
of Ok(e3):
  eqInt(int(e3[port]), 7070, "process overrides schema value")
  eqStr(getEnv("LOAM_S_PORT"), "7070", "process value is kept")
of Err(es):
  check(false, "process override failed: " & errorText(es))

# Atomicity: an invalid contract does not apply any value
clearKeys(allKeys)
let atomic = writeEnv("atomic",
  "LOAM_S_DB=secretvalue\nLOAM_S_BODY=not-a-number\n")
case loadEnv(atomic, c)
of Ok(_): check(false, "atomic invalid should fail")
of Err(_):
  check(not existsEnv("LOAM_S_DB"), "invalid contract leaves process untouched")

# A secret integer error never prints the value
var sb = newSchema()
let secretNum = sb.integer("LOAM_S_SECRET_NUM", secret = true)
let sc = sb.finish()
let secretBad = writeEnv("secret-bad",
  "LOAM_S_SECRET_NUM=TOP_SECRET_123\n")
clearKeys(allKeys)
case loadEnv(secretBad, sc)
of Ok(_): check(false, "secret integer should fail")
of Err(es):
  check(hasKind(es, eeInvalidValue), "secret integer kind")
  check(not errorText(es).contains("TOP_SECRET_123"), "secret error hides value")
check($secretNum == "LOAM_S_SECRET_NUM", "secret EnvKey name")

# A secret default never appears in the generated example
var hb = newSchema()
let hidden = hb.text("LOAM_S_HIDDEN", default = "TOP_SECRET_123", secret = true)
let hc = hb.finish()
check(not example(hc).contains("TOP_SECRET_123"), "secret default hidden in example")
check(not repr(hc).contains("TOP_SECRET_123"), "contract repr hides defaults")
check(not repr(hb).contains("TOP_SECRET_123"), "builder repr hides defaults")


# Example quoting round-trips a default with spaces and a dollar
var mb = newSchema()
let msg = mb.text("LOAM_S_MSG", default = "hello $world")
let mc = mb.finish()
let mex = example(mc)
check(mex.contains("LOAM_S_MSG=\"hello \\$world\""), "example quotes a dollar")
case parseEnv(mex)
of Ok(menv):
  case getString(menv, "LOAM_S_MSG")
  of Ok(v): eqStr(v, "hello $world", "example round-trips a dollar")
  of Err(e): check(false, "example missing message: " & $e)
of Err(es): check(false, "example does not parse: " & $es[0])
# Generated examples are deterministic and finish() is a snapshot
check(example(c) == example(c), "example is deterministic")
var fb = newSchema()
let firstKey = fb.text("LOAM_S_FIRST", default = "a")
let fc = fb.finish()
discard fb.text("LOAM_S_LATE", default = "b")
check(not example(fc).contains("LOAM_S_LATE"), "finish freezes the contract")

# nonEmpty text rejects an empty value
var nb = newSchema()
let ne = nb.text("LOAM_S_NE", nonEmpty = true)
let nc = nb.finish()
let neFile = writeEnv("nonempty", "LOAM_S_NE=\n")
case loadEnv(neFile, nc)
of Ok(_): check(false, "nonEmpty should fail")
of Err(es): check(hasKind(es, eeInvalidValue), "nonEmpty error kind")
# Process-only keys are ignored by the contract (CI secrets can live there)
try: putEnv("LOAM_S_PROC_ONLY", "x")
except: discard
clearKeys(["LOAM_S_DB", "LOAM_S_PORT", "LOAM_S_BODY", "LOAM_S_DEBUG",
           "LOAM_S_MODE", "LOAM_S_EXTRA", "LOAM_S_SECRET_NUM", "LOAM_S_HIDDEN"])
case loadEnv(valid, c)
of Ok(_): check(true, "process-only key is ignored")
of Err(es): check(false, "process-only key failed: " & errorText(es))
try: delEnv("LOAM_S_PROC_ONLY") except: discard
clearKeys(allKeys)
finish()