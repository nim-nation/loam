## loam/values — the effective environment as an immutable value.
##
## `Env` is a snapshot: process entries followed by the values that came from
## files. Values are never printed by `$` because `Env` deliberately has no
## `$`; a debug line must ask for `keys(env)` explicitly.

import std/[result, strutils]
import ./errors

type
  EnvEntry = object
    key: string
    value: string
    file: string
    line: int

  Env* = object
    entries: seq[EnvEntry]
    fileKeys: seq[string]
    files: seq[string]

func emptyEnv*(): Env =
  Env(entries: @[], fileKeys: @[], files: @[])

func findEntry(env: Env; key: string): int =
  var i = 0
  while i < env.entries.len:
    if env.entries[i].key == key:
      return i
    inc i
  result = -1

func hasString(keys: seq[string]; key: string): bool =
  var i = 0
  while i < keys.len:
    if keys[i] == key: return true
    inc i
  result = false

func has*(env: Env; key: string): bool =
  findEntry(env, key) >= 0

func len*(env: Env): int =
  env.entries.len

func keys*(env: Env): seq[string] =
  ## Every effective key, including process entries.
  result = @[]
  var i = 0
  while i < env.entries.len:
    result.add env.entries[i].key
    inc i

func fileKeys*(env: Env): seq[string] =
  ## Keys that came from `.env` files, even when the process overrides them.
  result = env.fileKeys

func loadedFiles*(env: Env): seq[string] =
  result = env.files

proc addProcessEntry*(env: var Env; key, value: string) =
  ## Internal-ish. Process entries are added first; a repeated key updates
  ## the value (the process environment itself has unique keys).
  let i = findEntry(env, key)
  if i >= 0:
    env.entries[i].value = value
  else:
    env.entries.add EnvEntry(key: key, value: value, file: "", line: 0)

proc addFileEntry*(env: var Env; key, value, file: string; line: int) =
  ## Internal-ish. The loader calls this only for keys the process does not
  ## already define; later files have already been merged by then.
  let i = findEntry(env, key)
  if i >= 0:
    env.entries[i].value = value
    env.entries[i].file = file
    env.entries[i].line = line
  else:
    env.entries.add EnvEntry(key: key, value: value, file: file, line: line)
  if not hasString(env.fileKeys, key):
    env.fileKeys.add key

proc addLoadedFile*(env: var Env; file: string) =
  env.files.add file

func parseIntStrict(s: string; value: var int): bool =
  ## Decimal only: optional sign, digits, no underscores, no hex, no spaces.
  ## The magnitude is accumulated in uint64 so low(int) is accepted on 64-bit.
  if s.len == 0: return false
  var i = 0
  var negative = false
  if s[0] == '-':
    negative = true
    inc i
  elif s[0] == '+':
    inc i
  if i >= s.len: return false
  var acc: uint64 = 0
  while i < s.len:
    let c = s[i]
    if c < '0' or c > '9': return false
    let d = uint64(ord(c) - ord('0'))
    if acc > (high(uint64) - d) div 10:
      return false
    acc = acc * 10 + d
    inc i
  let maxPositive = uint64(high(int))
  let maxNegative = maxPositive + 1'u64
  if negative:
    if acc > maxNegative: return false
    if acc == maxNegative:
      value = low(int)
    else:
      value = -int(acc)
  else:
    if acc > maxPositive: return false
    value = int(acc)
  result = true

proc parseIntValue*(s: string): Result[int, EnvError] =
  var v = 0
  if parseIntStrict(s, v):
    result = ok[int, EnvError](v)
  else:
    result = err[int, EnvError](
      envError(eeInvalidValue, detail = "expected integer"))

proc parseBoolValue*(s: string): Result[bool, EnvError] =
  let t = s.toLowerAscii()
  if t == "true" or t == "1":
    result = ok[bool, EnvError](true)
  elif t == "false" or t == "0":
    result = ok[bool, EnvError](false)
  else:
    result = err[bool, EnvError](envError(
      eeInvalidValue, detail = "expected true, false, 1 or 0"))

proc parsePortValue*(s: string): Result[uint16, EnvError] =
  var v = 0
  if parseIntStrict(s, v) and v >= 0 and v <= 65535:
    result = ok[uint16, EnvError](uint16(v))
  else:
    result = err[uint16, EnvError](envError(
      eeInvalidValue, detail = "expected port 0..65535"))

func withKey(e: EnvError; key: string): EnvError =
  result = e
  result.key = key

proc getString*(env: Env; key: string): Result[string, EnvError] =
  let i = findEntry(env, key)
  if i >= 0:
    result = ok[string, EnvError](env.entries[i].value)
  else:
    result = err[string, EnvError](envError(eeMissingKey, key = key))

proc getString*(env: Env; key, default: string): Result[string, EnvError] =
  let i = findEntry(env, key)
  if i >= 0:
    result = ok[string, EnvError](env.entries[i].value)
  else:
    result = ok[string, EnvError](default)

proc getInt*(env: Env; key: string): Result[int, EnvError] =
  case getString(env, key)
  of Ok(s):
    case parseIntValue(s)
    of Ok(v): result = ok[int, EnvError](v)
    of Err(e): result = err[int, EnvError](withKey(e, key))
  of Err(e):
    result = err[int, EnvError](e)

proc getInt*(env: Env; key: string; default: int): Result[int, EnvError] =
  let i = findEntry(env, key)
  if i < 0:
    result = ok[int, EnvError](default)
  else:
    case parseIntValue(env.entries[i].value)
    of Ok(v): result = ok[int, EnvError](v)
    of Err(e): result = err[int, EnvError](withKey(e, key))

proc getBool*(env: Env; key: string): Result[bool, EnvError] =
  case getString(env, key)
  of Ok(s):
    case parseBoolValue(s)
    of Ok(v): result = ok[bool, EnvError](v)
    of Err(e): result = err[bool, EnvError](withKey(e, key))
  of Err(e):
    result = err[bool, EnvError](e)

proc getBool*(env: Env; key: string; default: bool): Result[bool, EnvError] =
  let i = findEntry(env, key)
  if i < 0:
    result = ok[bool, EnvError](default)
  else:
    case parseBoolValue(env.entries[i].value)
    of Ok(v): result = ok[bool, EnvError](v)
    of Err(e): result = err[bool, EnvError](withKey(e, key))

proc getPort*(env: Env; key: string): Result[uint16, EnvError] =
  case getString(env, key)
  of Ok(s):
    case parsePortValue(s)
    of Ok(v): result = ok[uint16, EnvError](v)
    of Err(e): result = err[uint16, EnvError](withKey(e, key))
  of Err(e):
    result = err[uint16, EnvError](e)

proc getPort*(env: Env; key: string; default: uint16): Result[uint16, EnvError] =
  let i = findEntry(env, key)
  if i < 0:
    result = ok[uint16, EnvError](default)
  else:
    case parsePortValue(env.entries[i].value)
    of Ok(v): result = ok[uint16, EnvError](v)
    of Err(e): result = err[uint16, EnvError](withKey(e, key))

proc require*(env: Env; key: string): Result[string, EnvError] =
  let i = findEntry(env, key)
  if i < 0:
    result = err[string, EnvError](envError(eeMissingKey, key = key))
  elif env.entries[i].value.len == 0:
    result = err[string, EnvError](envError(
      eeInvalidValue, key = key, detail = "empty value is not allowed"))
  else:
    result = ok[string, EnvError](env.entries[i].value)

func originOf*(env: Env; key: string): tuple[file: string; line: int] =
  ## Where a key came from. Process entries answer ("", 0).
  let i = findEntry(env, key)
  if i >= 0:
    result = (file: env.entries[i].file, line: env.entries[i].line)
  else:
    result = (file: "", line: 0)

proc recordFileKey*(env: var Env; key: string) =
  ## Internal-ish. Keeps validation aware of a file key that the process
  ## value overrides, without changing the effective value.
  if not hasString(env.fileKeys, key):
    env.fileKeys.add key

func repr*(env: Env): string =
  ## Safe debug representation: never the values. `echo env` still does not
  ## compile; `repr(env)` is the one debug form that is allowed.
  result = "Env(" & $env.entries.len & " keys)"
