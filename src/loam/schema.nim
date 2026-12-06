## loam/schema — an opt-in contract on top of the core.
##
## A contract declares keys, types, defaults and constraints once. `loadEnv`
## with a contract validates every key before touching the process and returns
## a `CheckedEnv` whose typed keys are total. `example(contract)` generates
## the `.env.example` artifact from the same declaration.
##
## This module is deliberately separate from `loam`: applications with two
## keys do not pay for it, and libraries can keep using the core only.

import std/[result, strutils, assertions]
import ./[errors, values, parse, load]

type
  SchemaKind* = enum
    skText, skInteger, skBoolean, skPort, skOneOf

  SchemaSpec = object
    key: string
    kind: SchemaKind
    required: bool
    hasDefault: bool
    defaultText: string
    minInt: int
    maxInt: int
    allowed: seq[string]
    secret: bool
    nonEmpty: bool

  SchemaBuilder* = object
    specs: seq[SchemaSpec]

  Contract* = object
    specs: seq[SchemaSpec]

  EnvKey*[T] = object
    name: string
    kind: SchemaKind

  CheckedEnv* = object
    env: Env
    contract: Contract

func specExists(b: SchemaBuilder; key: string): bool =
  var i = 0
  while i < b.specs.len:
    if b.specs[i].key == key: return true
    inc i
  result = false

func contractSpec(contract: Contract; key: string): int =
  var i = 0
  while i < contract.specs.len:
    if contract.specs[i].key == key: return i
    inc i
  result = -1

func contractHas(contract: Contract; key: string): bool =
  contractSpec(contract, key) >= 0

func kindName(kind: SchemaKind): string =
  case kind
  of skText: "text"
  of skInteger: "integer"
  of skBoolean: "boolean"
  of skPort: "port"
  of skOneOf: "one of"

func allowedText(spec: SchemaSpec): string =
  result = ""
  var i = 0
  while i < spec.allowed.len:
    if i > 0: result.add "|"
    result.add spec.allowed[i]
    inc i

func hasControl(s: string): bool =
  var i = 0
  while i < s.len:
    let c = s[i]
    if c == char(0) or (c < ' ' and c != '\n' and c != '\r' and c != '\t'):
      return true
    inc i
  result = false

proc addKey[T](b: var SchemaBuilder; key: string; kind: SchemaKind;
               required: bool; hasDefault: bool; defaultText: string;
               minInt: int; maxInt: int; allowed: seq[string];
               secret: bool; nonEmpty: bool): EnvKey[T] =
  if not validKey(key):
    raiseAssert("loam/schema: invalid key '" & key & "'")
  if specExists(b, key):
    raiseAssert("loam/schema: duplicate key '" & key & "'")
  if minInt > maxInt:
    raiseAssert("loam/schema: min > max for '" & key & "'")
  if hasDefault and kind == skText:
    var ci = 0
    while ci < defaultText.len:
      let c = defaultText[ci]
      if c == char(0) or (c < ' ' and c != '\n' and c != '\r' and c != '\t'):
        raiseAssert("loam/schema: control character in default for '" & key & "'")
      inc ci
  if hasDefault:
    case kind
    of skText:
      discard
    of skInteger:
      case parseIntValue(defaultText)
      of Ok(v):
        if v < minInt or v > maxInt:
          raiseAssert("loam/schema: default outside range for '" & key & "'")
      of Err(_):
        raiseAssert("loam/schema: bad integer default for '" & key & "'")
    of skBoolean:
      case parseBoolValue(defaultText)
      of Ok(_): discard
      of Err(_):
        raiseAssert("loam/schema: bad boolean default for '" & key & "'")
    of skPort:
      case parsePortValue(defaultText)
      of Ok(_): discard
      of Err(_):
        raiseAssert("loam/schema: bad port default for '" & key & "'")
    of skOneOf:
      var found = false
      var i = 0
      while i < allowed.len:
        if allowed[i] == defaultText:
          found = true
          break
        inc i
      if not found:
        raiseAssert("loam/schema: default is not one of the allowed values for '" &
                    key & "'")
  b.specs.add SchemaSpec(key: key, kind: kind, required: required,
                         hasDefault: hasDefault, defaultText: defaultText,
                         minInt: minInt, maxInt: maxInt, allowed: allowed,
                         secret: secret, nonEmpty: nonEmpty)
  result = EnvKey[T](name: key, kind: kind)

proc newSchema*(): SchemaBuilder =
  SchemaBuilder(specs: @[])

proc text*(b: var SchemaBuilder; key: string; secret = false;
           nonEmpty = false): EnvKey[string] =
  addKey[string](b, key, skText, true, false, "", 0, 0, @[], secret, nonEmpty)

proc text*(b: var SchemaBuilder; key, default: string; secret = false;
           nonEmpty = false): EnvKey[string] =
  addKey[string](b, key, skText, false, true, default, 0, 0, @[], secret,
                 nonEmpty)

proc integer*(b: var SchemaBuilder; key: string; min = low(int);
              max = high(int); secret = false): EnvKey[int] =
  addKey[int](b, key, skInteger, true, false, "", min, max, @[], secret, false)

proc integer*(b: var SchemaBuilder; key: string; default: int;
              min = low(int); max = high(int);
              secret = false): EnvKey[int] =
  addKey[int](b, key, skInteger, false, true, $default, min, max, @[], secret,
              false)

proc boolean*(b: var SchemaBuilder; key: string;
              secret = false): EnvKey[bool] =
  addKey[bool](b, key, skBoolean, true, false, "", 0, 0, @[], secret, false)

proc boolean*(b: var SchemaBuilder; key: string; default: bool;
              secret = false): EnvKey[bool] =
  addKey[bool](b, key, skBoolean, false, true,
               (if default: "true" else: "false"), 0, 0, @[], secret, false)

proc port*(b: var SchemaBuilder; key: string;
           secret = false): EnvKey[uint16] =
  addKey[uint16](b, key, skPort, true, false, "", 0, 65535, @[], secret, false)

proc port*(b: var SchemaBuilder; key: string; default: uint16;
           secret = false): EnvKey[uint16] =
  addKey[uint16](b, key, skPort, false, true, $default, 0, 65535, @[], secret,
                 false)

proc oneOf*(b: var SchemaBuilder; key: string; allowed: seq[string];
            secret = false): EnvKey[string] =
  if allowed.len == 0:
    raiseAssert("loam/schema: oneOf needs at least one value for '" & key & "'")
  addKey[string](b, key, skOneOf, true, false, "", 0, 0, allowed, secret, false)

proc oneOf*(b: var SchemaBuilder; key: string; allowed: seq[string];
            default: string; secret = false): EnvKey[string] =
  if allowed.len == 0:
    raiseAssert("loam/schema: oneOf needs at least one value for '" & key & "'")
  addKey[string](b, key, skOneOf, false, true, default, 0, 0, allowed, secret,
                 false)

proc finish*(b: SchemaBuilder): Contract =
  ## Freeze the contract. Duplicate keys and bad defaults are programmer
  ## errors and abort here, like jot's builder assertions. The specs are
  ## copied so a builder kept by the caller cannot mutate the contract.
  var specs: seq[SchemaSpec] = @[]
  var i = 0
  while i < b.specs.len:
    specs.add b.specs[i]
    inc i
  result = Contract(specs: specs)

func `$`*[T](key: EnvKey[T]): string =
  key.name

func rangeText(spec: SchemaSpec): string =
  if spec.minInt != low(int) and spec.maxInt != high(int):
    result = $spec.minInt & ".." & $spec.maxInt
  elif spec.minInt != low(int):
    result = ">= " & $spec.minInt
  elif spec.maxInt != high(int):
    result = "<= " & $spec.maxInt
  else:
    result = "an integer"

proc checkSpec(spec: SchemaSpec; env: Env): seq[EnvError] =
  result = @[]
  if not has(env, spec.key):
    if spec.required:
      result.add envError(eeMissingKey, key = spec.key)
    return
  case spec.kind
  of skText:
    case getString(env, spec.key)
    of Ok(v):
      if spec.nonEmpty and v.len == 0:
        result.add envError(eeInvalidValue, key = spec.key,
                            detail = "must not be empty")
    of Err(e):
      result.add e
  of skInteger:
    case getInt(env, spec.key)
    of Ok(v):
      if v < spec.minInt or v > spec.maxInt:
        result.add envError(eeInvalidValue, key = spec.key,
                            detail = "expected " & rangeText(spec))
    of Err(e):
      result.add e
  of skBoolean:
    case getBool(env, spec.key)
    of Ok(_): discard
    of Err(e): result.add e
  of skPort:
    case getPort(env, spec.key)
    of Ok(_): discard
    of Err(e): result.add e
  of skOneOf:
    case getString(env, spec.key)
    of Ok(v):
      var found = false
      var i = 0
      while i < spec.allowed.len:
        if spec.allowed[i] == v:
          found = true
          break
        inc i
      if not found:
        result.add envError(eeInvalidValue, key = spec.key,
                            detail = "expected one of " & allowedText(spec))
    of Err(e):
      result.add e

proc validate*(contract: Contract; env: Env): seq[EnvError] =
  ## Every required key, every type/range/enum, and every file key that is
  ## not declared. Process-only keys are ignored.
  result = @[]
  var i = 0
  while i < contract.specs.len:
    let problems = checkSpec(contract.specs[i], env)
    var j = 0
    while j < problems.len:
      result.add problems[j]
      inc j
    inc i
  let files = fileKeys(env)
  i = 0
  while i < files.len:
    if not contractHas(contract, files[i]):
      let origin = originOf(env, files[i])
      result.add envError(eeUnexpectedKey, file = origin.file,
                          line = origin.line, key = files[i])
    inc i

proc loadEnv*(paths: openArray[string];
              contract: Contract): Result[CheckedEnv, seq[EnvError]] =
  ## Read, validate, then apply. Validation failure leaves the process
  ## environment untouched.
  case readEnv(paths)
  of Ok(env):
    let problems = validate(contract, env)
    if problems.len > 0:
      result = err[CheckedEnv, seq[EnvError]](problems)
    else:
      case applyEnv(env)
      of Ok(_): result = ok[CheckedEnv, seq[EnvError]](
        CheckedEnv(env: env, contract: contract))
      of Err(e): result = err[CheckedEnv, seq[EnvError]](@[e])
  of Err(es):
    result = err[CheckedEnv, seq[EnvError]](es)

proc loadEnv*(path: string; contract: Contract): Result[CheckedEnv, seq[EnvError]] =
  loadEnv(@[path], contract)

proc `[]`*[T](checked: CheckedEnv; key: EnvKey[T]): T =
  let idx = contractSpec(checked.contract, key.name)
  if idx < 0:
    raiseAssert("loam/schema: key '" & key.name & "' is not in this contract")
  let spec = checked.contract.specs[idx]
  when T is string:
    if spec.kind != skText and spec.kind != skOneOf:
      raiseAssert("loam/schema: EnvKey type mismatch for '" & key.name & "'")
  elif T is int:
    if spec.kind != skInteger:
      raiseAssert("loam/schema: EnvKey type mismatch for '" & key.name & "'")
  elif T is bool:
    if spec.kind != skBoolean:
      raiseAssert("loam/schema: EnvKey type mismatch for '" & key.name & "'")
  elif T is uint16:
    if spec.kind != skPort:
      raiseAssert("loam/schema: EnvKey type mismatch for '" & key.name & "'")
  else:
    raiseAssert("loam/schema: unsupported EnvKey type")
  var raw = ""
  let found = has(checked.env, key.name)
  if found:
    case getString(checked.env, key.name)
    of Ok(v): raw = v
    of Err(_):
      raiseAssert("loam/schema: validated key disappeared: '" & key.name & "'")
  elif spec.hasDefault:
    raw = spec.defaultText
  else:
    raiseAssert("loam/schema: required key is missing: '" & key.name & "'")
  when T is string:
    result = raw
  elif T is int:
    case parseIntValue(raw)
    of Ok(v): result = v
    of Err(_):
      raiseAssert("loam/schema: integer validation was bypassed")
  elif T is bool:
    case parseBoolValue(raw)
    of Ok(v): result = v
    of Err(_):
      raiseAssert("loam/schema: boolean validation was bypassed")
  elif T is uint16:
    case parsePortValue(raw)
    of Ok(v): result = v
    of Err(_):
      raiseAssert("loam/schema: port validation was bypassed")
  else:
    raiseAssert("loam/schema: unsupported EnvKey type")

func quoteExample(s: string): string =
  if s.len == 0:
    return ""
  var needs = false
  var i = 0
  while i < s.len:
    let c = s[i]
    if c in {' ', '\t', '\n', '\r', '#', '$', '\'', '"', '\\'}:
      needs = true
      break
    inc i
  if not needs:
    return s
  result = "\""
  i = 0
  while i < s.len:
    let c = s[i]
    case c
    of '\\': result.add "\\\\"
    of '"': result.add "\\\""
    of '$': result.add "\\$"
    of '\n': result.add "\\n"
    of '\r': result.add "\\r"
    of '\t': result.add "\\t"
    else: result.add c
    inc i
  result.add "\""

func exampleValue(spec: SchemaSpec): string =
  if spec.secret:
    result = ""
  elif spec.hasDefault:
    result = quoteExample(spec.defaultText)
  else:
    result = ""

func commentFor(spec: SchemaSpec): string =
  result = "# " & spec.key & " - " & kindName(spec.kind)
  if spec.kind == skOneOf:
    result.add " " & allowedText(spec)
  if spec.required:
    result.add ", required"
  elif spec.hasDefault:
    if spec.secret:
      result.add ", default hidden"
    else:
      result.add ", default " & quoteExample(spec.defaultText)
  if spec.kind == skInteger:
    if spec.minInt != low(int) and spec.maxInt != high(int):
      result.add ", " & $spec.minInt & ".." & $spec.maxInt
    elif spec.minInt != low(int):
      result.add ", >= " & $spec.minInt
    elif spec.maxInt != high(int):
      result.add ", <= " & $spec.maxInt
  if spec.nonEmpty:
    result.add ", non-empty"
  if spec.secret:
    result.add ", secret"

proc example*(contract: Contract): string =
  ## Generate a deterministic .env.example. Secret keys always render empty.
  result = ""
  var i = 0
  while i < contract.specs.len:
    let spec = contract.specs[i]
    result.add commentFor(spec)
    result.add "\n"
    result.add spec.key
    result.add "="
    result.add exampleValue(spec)
    result.add "\n"
    inc i

func repr*(builder: SchemaBuilder): string =
  result = "SchemaBuilder(" & $builder.specs.len & " keys)"

func repr*(contract: Contract): string =
  result = "Contract(" & $contract.specs.len & " keys)"

func repr*[T](key: EnvKey[T]): string =
  result = "EnvKey(" & key.name & ")"

func repr*(checked: CheckedEnv): string =
  result = "CheckedEnv(" & $checked.env.len & " keys)"
