import std/[syncio, result, assertions, envvars, strutils]
import loam
import ./harness

proc writeEnv(name, text: string): string =
  result = "nimcache/loam-test-" & name & ".env"
  discard tryWriteFile(result, text)

proc clearKeys(keys: openArray[string]) =
  var i = 0
  while i < keys.len:
    try: delEnv(keys[i])
    except: discard
    inc i

proc val(env: Env; key: string): string =
  case getString(env, key)
  of Ok(v): result = v
  of Err(e): raiseAssert("missing " & key & ": " & $e)

proc mustEnv(text: string): Env =
  case parseEnv(text)
  of Ok(e): result = e
  of Err(es): raiseAssert("parse failed: " & $es[0])

# A module-level variable named env must not collide with a loam module.
let env = mustEnv("LOAM_T_TOP=top\n")
case getString(env, "LOAM_T_TOP")
of Ok(v): eqStr(v, "top", "module-level env variable")
of Err(e): check(false, "module-level env: " & $e)

let p1 = writeEnv("p1", "LOAM_T_A=first\nLOAM_T_B=base\n")
let p2 = writeEnv("p2", "LOAM_T_A=second\n")
let p3 = writeEnv("p3", "LOAM_T_URL=http://${LOAM_T_HOST}:8080\n")
let bad = writeEnv("bad", "LOAM_T_BAD=1\nLOAM_T_BAD=2\n")
let atom = writeEnv("atom", "LOAM_T_ATOMIC=one\n")

# A directory is an error, not a missing file
case readEnv(@["nimcache"])
of Ok(_): check(false, "directory should fail")
of Err(es):
  var found = false
  var i = 0
  while i < es.len:
    if es[i].kind == eeIo: found = true
    inc i
  check(found, "directory reports eeIo")

# An empty value is applied as an explicit empty variable
clearKeys(["LOAM_T_EMPTY"])
let emptyFile = writeEnv("empty", "LOAM_T_EMPTY=\n")
case loadEnv(@[emptyFile])
of Ok(_):
  check(existsEnv("LOAM_T_EMPTY"), "empty value exists")
  eqStr(getEnv("LOAM_T_EMPTY"), "", "empty value is empty")
of Err(es): check(false, "empty value failed: " & $es[0])

# envFiles with a directory prefix
let layered = envFiles("development", "config")
eqStr(layered[0], "config/.env", "envFiles dir base")
eqStr(layered[3], "config/.env.development.local", "envFiles dir mode local")

clearKeys(["LOAM_T_EMPTY"])
clearKeys(["LOAM_T_A", "LOAM_T_B", "LOAM_T_URL", "LOAM_T_HOST",
           "LOAM_T_ATOMIC", "LOAM_T_FILL", "LOAM_T_FILL2", "LOAM_T_BAD"])

# Precedence: process > later file > earlier file
try: putEnv("LOAM_T_A", "process")
except: discard
case loadEnv(@[p1, p2])
of Ok(e1):
  eqStr(val(e1, "LOAM_T_A"), "process", "process wins")
  eqStr(val(e1, "LOAM_T_B"), "base", "earlier file fills a gap")
  eqInt(loadedFiles(e1).len, 2, "loaded files")
of Err(es): check(false, "load p1/p2 failed: " & $es[0])

clearKeys(["LOAM_T_A", "LOAM_T_B", "LOAM_T_URL", "LOAM_T_HOST"])
case loadEnv(@[p1, p2])
of Ok(e2):
  eqStr(val(e2, "LOAM_T_A"), "second", "later file wins")
of Err(es): check(false, "load p1/p2 without process failed: " & $es[0])

# A single path overload
clearKeys(["LOAM_T_A", "LOAM_T_B"])
case loadEnv(p1)
of Ok(e3):
  eqStr(val(e3, "LOAM_T_A"), "first", "path overload")
of Err(es): check(false, "path overload failed: " & $es[0])

# Missing file is not an error
case loadEnv(@["nimcache/loam-test-absent.env"])
of Ok(e4):
  eqInt(loadedFiles(e4).len, 0, "missing file skipped")
of Err(es): check(false, "missing file should be ignored: " & $es[0])

# Duplicate in one file is an error
case loadEnv(@[bad])
of Ok(_): check(false, "duplicate file should fail")
of Err(es):
  var found = false
  var i = 0
  while i < es.len:
    if es[i].kind == eeDuplicateKey: found = true
    inc i
  check(found, "duplicate key error")

# Parse errors do not mutate the process
clearKeys(["LOAM_T_ATOMIC"])
case loadEnv(@[atom, bad])
of Ok(_): check(false, "atomic load should fail")
of Err(_):
  check(not existsEnv("LOAM_T_ATOMIC"), "parse error leaves the process untouched")

# Interpolation errors are atomic too
let interpBad = writeEnv("interp-bad", "LOAM_T_ATOMIC=${MISSING}\n")
clearKeys(["LOAM_T_ATOMIC"])
case loadEnv(@[interpBad])
of Ok(_): check(false, "interpolation error should fail")
of Err(_):
  check(not existsEnv("LOAM_T_ATOMIC"), "interpolation error leaves the process untouched")

# readEnv never mutates; applyEnv fills only missing keys
clearKeys(["LOAM_T_FILL", "LOAM_T_FILL2"])
let fill = writeEnv("fill", "LOAM_T_FILL=file\nLOAM_T_FILL2=file2\n")
case readEnv(@[fill])
of Ok(e5):
  check(not existsEnv("LOAM_T_FILL"), "readEnv does not mutate")
  discard applyEnv(e5)
  eqStr(getEnv("LOAM_T_FILL"), "file", "applyEnv fills a missing key")
  eqStr(getEnv("LOAM_T_FILL2"), "file2", "applyEnv fills another key")
of Err(es): check(false, "readEnv failed: " & $es[0])

# Process values are not overwritten by a file
try: putEnv("LOAM_T_FILL", "process")
except: discard
clearKeys(["LOAM_T_FILL2"])
case loadEnv(@[fill])
of Ok(e6):
  eqStr(val(e6, "LOAM_T_FILL"), "process", "effective value is process")
  eqStr(getEnv("LOAM_T_FILL"), "process", "applyEnv keeps process")
of Err(es): check(false, "fill load failed: " & $es[0])

# Interpolation across files and process precedence
clearKeys(["LOAM_T_HOST", "LOAM_T_URL", "LOAM_T_A", "LOAM_T_B"])
try: putEnv("LOAM_T_HOST", "prod")
except: discard
case loadEnv(@[p1, p2, p3])
of Ok(e7):
  eqStr(val(e7, "LOAM_T_URL"), "http://prod:8080", "cross-file interpolation")
of Err(es): check(false, "interpolation load failed: " & $es[0])

# envFiles names the conventional layers, later wins
let layers = envFiles("development")
eqInt(layers.len, 4, "envFiles length")
eqStr(layers[0], ".env", "envFiles base")
eqStr(layers[1], ".env.development", "envFiles mode")
eqStr(layers[2], ".env.local", "envFiles local")
eqStr(layers[3], ".env.development.local", "envFiles mode local")

# validateFile: missing and unexpected keys
let fileEnv = mustEnv("LOAM_T_A=1\nLOAM_T_B=2\n")
let example = writeEnv("example", "LOAM_T_A=\nLOAM_T_C=\n")
let problems = validateFile(fileEnv, example)
var missing = false
var unexpected = false
var i = 0
while i < problems.len:
  if problems[i].kind == eeMissingKey: missing = true
  if problems[i].kind == eeUnexpectedKey: unexpected = true
  inc i
check(missing, "validateFile finds a missing key")
check(unexpected, "validateFile finds an unexpected key")

let dirExample = validateFile(fileEnv, "nimcache")
check(dirExample.len == 1 and dirExample[0].kind == eeIo,
      "validateFile reports a directory")
let noExample = validateFile(fileEnv, "nimcache/loam-test-no-example.env")
check(noExample.len == 1 and noExample[0].kind == eeMissingFile,
      "validateFile reports a missing example")

clearKeys(["LOAM_T_A", "LOAM_T_B", "LOAM_T_URL", "LOAM_T_HOST",
           "LOAM_T_ATOMIC", "LOAM_T_FILL", "LOAM_T_FILL2", "LOAM_T_BAD"])

finish()