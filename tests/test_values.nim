import std/[syncio, result, assertions, envvars]
import loam
import ./harness

proc mustEnv(text: string): Env =
  case parseEnv(text)
  of Ok(e): result = e
  of Err(es): raiseAssert("parse failed: " & $es[0])

let env = mustEnv("A=1\nB=TRUE\nC=0\nD=0\nE=65535\nF=hex\nG=+42\nH=-7\n" &
                   "I=1_000\nJ=\nK=hello\n")

# getInt: required, default, strict syntax
eqInt(getInt(env, "A").get(-1), 1, "getInt")
eqInt(getInt(env, "MISSING", 5).get(-1), 5, "getInt default")
check(getInt(env, "MISSING").isErr, "getInt missing is err")
check(getInt(env, "F").isErr, "getInt hex is err")
check(getInt(env, "I").isErr, "getInt underscore is err")
check(getInt(env, "J").isErr, "getInt empty is err")
eqInt(getInt(env, "G").get(0), 42, "getInt plus")
eqInt(getInt(env, "H").get(0), -7, "getInt minus")

# getBool: case-insensitive true/false/1/0 only
eqBool(getBool(env, "B").get(false), true, "getBool TRUE")
eqBool(getBool(env, "C").get(true), false, "getBool 0")
check(getBool(env, "MISSING").isErr, "getBool missing is err")
check(getBool(env, "K").isErr, "getBool yes/no is err")
check(getBool(env, "J").isErr, "getBool empty is err")

# getPort boundaries
eqInt(int(getPort(env, "D").get(1'u16)), 0, "getPort 0")
eqInt(int(getPort(env, "E").get(0'u16)), 65535, "getPort 65535")
check(getPort(env, "F").isErr, "getPort text is err")
check(getPort(env, "MISSING").isErr, "getPort missing is err")

# getString and require
eqStr(getString(env, "K").get(""), "hello", "getString")
eqStr(getString(env, "MISSING", "fallback").get(""), "fallback", "getString default")
check(getString(env, "MISSING").isErr, "getString missing is err")
eqStr(getString(env, "J").get("x"), "", "getString empty is ok")
eqStr(require(env, "K").get(""), "hello", "require present")
check(require(env, "MISSING").isErr, "require missing is err")
check(require(env, "J").isErr, "require empty is err")

# Env introspection
check(has(env, "A"), "has")
check(not has(env, "MISSING"), "has missing")
check(keys(env).len == 11, "keys length")
check(len(env) == 11, "len")
eqInt(fileKeys(env).len, 11, "fileKeys")
eqInt(loadedFiles(env).len, 0, "parseEnv has no loaded files")
let origin = originOf(env, "A")
eqStr(origin.file, "", "parseEnv origin file")
eqInt(origin.line, 1, "parseEnv origin line")

# Error formatting is stable and value-free
let e = envError(eeSyntax, file = "x.env", line = 3, key = "K", detail = "bad")
eqStr($e, "x.env:3 K: invalid .env syntax (bad)", "EnvError formatting")
let e2 = envError(eeInvalidValue, key = "K")
eqStr($e2, "K: invalid value", "EnvError formatting without file")

# parseEnv can carry a file name for diagnostics
case parseEnv("A=1\nB=2\nB=3\n", file = "config.env")
of Ok(_): check(false, "duplicate with file should fail")
of Err(es):
  check(es.len > 0, "duplicate with file has errors")
  eqStr(es[0].file, "config.env", "parseEnv file name")

# Integer boundaries, including low(int) on 64-bit
let lowEnv = mustEnv("A=" & $low(int) & "\n")
eqInt(getInt(lowEnv, "A").get(0), low(int), "getInt low(int)")
let highEnv = mustEnv("A=" & $high(int) & "\n")
eqInt(getInt(highEnv, "A").get(0), high(int), "getInt high(int)")
let overEnv = mustEnv("A=" & $high(int) & "0\n")
check(getInt(overEnv, "A").isErr, "getInt positive overflow is err")
let underEnv = mustEnv("A=-" & $high(int) & "0\n")
check(getInt(underEnv, "A").isErr, "getInt negative overflow is err")
finish()