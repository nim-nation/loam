## loam/load — file I/O, process precedence and atomic application.
##
## `readEnv` never mutates the process. `loadEnv` applies only after every
## file parsed and every interpolation resolved. `loadEnv(paths, contract)`
## in loam/schema validates before applying, too.

import std/[result, syncio, os, envvars, assertions]
import ./[errors, values, parse]

func validMode(mode: string): bool =
  if mode.len == 0: return false
  var i = 0
  while i < mode.len:
    let c = mode[i]
    if not (c in {'A'..'Z', 'a'..'z', '0'..'9', '_', '-'}):
      return false
    inc i
  result = true

proc envFiles*(mode: string; dir = "."): seq[string] =
  ## The conventional layers, in increasing precedence:
  ## `.env`, `.env.<mode>`, `.env.local`, `.env.<mode>.local`.
  ## `mode` is explicit; this helper never reads APP_ENV or NODE_ENV.
  if mode.len == 0:
    if dir == ".":
      result = @[".env", ".env.local"]
    else:
      result = @[dir / ".env", dir / ".env.local"]
    return
  if not validMode(mode):
    raiseAssert("loam: invalid environment mode '" & mode & "'")
  if dir == ".":
    result = @[".env", ".env." & mode, ".env.local", ".env." & mode & ".local"]
  else:
    result = @[dir / ".env", dir / (".env." & mode), dir / ".env.local",
               dir / (".env." & mode & ".local")]

proc processEnv*(): Env =
  ## A snapshot of the process environment.
  result = emptyEnv()
  for key, value in envPairs():
    result.addProcessEntry(key, value)

func findParsed(entries: seq[ParsedEntry]; key: string): int =
  var i = 0
  while i < entries.len:
    if entries[i].key == key: return i
    inc i
  result = -1

proc readEnv*(paths: openArray[string]): Result[Env, seq[EnvError]] =
  ## Read, merge (later files win) and interpolate. The process environment
  ## is the precedence layer but is not modified.
  var errors: seq[EnvError] = @[]
  var merged: seq[ParsedEntry] = @[]
  var loaded: seq[string] = @[]
  let base = processEnv()
  var i = 0
  while i < paths.len:
    let path = paths[i]
    if fileExists(path):
      try:
        let text = readFile(path)
        case parseEntries(text, path)
        of Ok(entries):
          var j = 0
          while j < entries.len:
            let idx = findParsed(merged, entries[j].key)
            if idx >= 0:
              merged[idx] = entries[j]
            else:
              merged.add entries[j]
            inc j
          loaded.add path
        of Err(es):
          var j = 0
          while j < es.len:
            errors.add es[j]
            inc j
      except:
        errors.add envError(eeIo, file = path, detail = "could not read file")
    elif dirExists(path):
      errors.add envError(eeIo, file = path, detail = "path is a directory")
    inc i
  if errors.len > 0:
    return err[Env, seq[EnvError]](errors)
  case resolveEntries(merged, base)
  of Ok(fileEnv):
    var effective = base
    var j = 0
    while j < fileEnv.fileKeys.len:
      let key = fileEnv.fileKeys[j]
      let origin = originOf(fileEnv, key)
      if has(effective, key):
        effective.recordFileKey(key)
      else:
        case getString(fileEnv, key)
        of Ok(value):
          effective.addFileEntry(key, value, origin.file, origin.line)
        of Err(e):
          errors.add e
      inc j
    j = 0
    while j < loaded.len:
      effective.addLoadedFile(loaded[j])
      inc j
    if errors.len > 0:
      result = err[Env, seq[EnvError]](errors)
    else:
      result = ok[Env, seq[EnvError]](effective)
  of Err(es):
    result = err[Env, seq[EnvError]](es)

proc applyEnv*(env: Env): Result[int, EnvError] =
  ## Fill the process environment with file keys that are not already set.
  ## Process values always win. A parse error must be resolved before this is
  ## called; a mid-way OS error can leave a partial update.
  var applied = 0
  var keys = fileKeys(env)
  var i = 0
  while i < keys.len:
    let key = keys[i]
    if not existsEnv(key):
      case getString(env, key)
      of Ok(value):
        try:
          putEnv(key, value)
          inc applied
        except:
          return err[int, EnvError](envError(
            eeIo, key = key, detail = "could not set environment variable"))
      of Err(e):
        return err[int, EnvError](e)
    inc i
  result = ok[int, EnvError](applied)

proc loadEnv*(paths: openArray[string]): Result[Env, seq[EnvError]] =
  ## Read + apply. The canonical loader for applications.
  case readEnv(paths)
  of Ok(env):
    case applyEnv(env)
    of Ok(_): result = ok[Env, seq[EnvError]](env)
    of Err(e): result = err[Env, seq[EnvError]](@[e])
  of Err(es):
    result = err[Env, seq[EnvError]](es)

proc loadEnv*(path = ".env"): Result[Env, seq[EnvError]] =
  loadEnv(@[path])

proc validateFile*(env: Env; path = ".env.example"): seq[EnvError] =
  ## Read the example file and compare key presence. A missing or unreadable
  ## example is reported as an EnvError in the returned list.
  if dirExists(path):
    return @[envError(eeIo, file = path, detail = "path is a directory")]
  if not fileExists(path):
    return @[envError(eeMissingFile, file = path)]
  try:
    let text = readFile(path)
    result = validate(env, text, path)
  except:
    result = @[envError(eeIo, file = path, detail = "could not read file")]