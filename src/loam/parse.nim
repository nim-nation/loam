## loam/parse — the .env grammar and interpolation, without I/O.
##
## The parser is deliberately strict and the rules have IDs in
## docs/grammar.md. It processes quotes and escapes, then resolves ${VAR}
## against a base Env plus the file's own entries. It never prints a value.

import std/[result, strutils]
import ./[errors, values]

const
  LoamMaxBytes* = 1024 * 1024
  LoamMaxKey* = 128
  EscapedDollar = char(0)  ## NUL is rejected in input, so it is a safe marker

type
  ParsedEntry* = object
    key*: string
    value*: string
    file*: string
    line*: int
    interpolate*: bool

  Parser = object
    text: string
    file: string
    i: int
    line: int
    entries: seq[ParsedEntry]
    keys: seq[string]
    errors: seq[EnvError]

func isKeyStart(c: char): bool =
  c in {'A'..'Z', 'a'..'z', '_'}

func isKeyChar(c: char): bool =
  isKeyStart(c) or (c in {'0'..'9'})

func validKey*(s: string): bool =
  if s.len == 0 or s.len > LoamMaxKey: return false
  if not isKeyStart(s[0]): return false
  var i = 1
  while i < s.len:
    if not isKeyChar(s[i]): return false
    inc i
  result = true

func containsString(xs: seq[string]; s: string): bool =
  var i = 0
  while i < xs.len:
    if xs[i] == s: return true
    inc i
  result = false

func findEntryIndex(entries: seq[ParsedEntry]; key: string): int =
  var i = 0
  while i < entries.len:
    if entries[i].key == key: return i
    inc i
  result = -1

proc addError(p: var Parser; kind: EnvErrorKind; detail = ""; key = "") =
  p.errors.add envError(kind, file = p.file, line = p.line, key = key,
                        detail = detail)

proc skipHorizontal(p: var Parser) =
  while p.i < p.text.len and (p.text[p.i] == ' ' or p.text[p.i] == '\t'):
    inc p.i

proc skipLine(p: var Parser) =
  while p.i < p.text.len and p.text[p.i] != '\n':
    inc p.i
  if p.i < p.text.len:
    inc p.i
    inc p.line

func matchesWord(text: string; at: int; word: string): bool =
  if at + word.len > text.len: return false
  var i = 0
  while i < word.len:
    if text[at + i] != word[i]: return false
    inc i
  if at + word.len < text.len:
    let n = text[at + word.len]
    if n != ' ' and n != '\t': return false
  result = true

proc addEntry(p: var Parser; key, value: string; line: int;
              interpolate: bool) =
  if containsString(p.keys, key):
    p.errors.add envError(eeDuplicateKey, file = p.file, line = line,
                          key = key, detail = "first definition wins is not allowed")
    return
  p.keys.add key
  p.entries.add ParsedEntry(key: key, value: value, file: p.file,
                            line: line, interpolate: interpolate)

func replaceSentinel(s: string): string =
  result = ""
  var i = 0
  while i < s.len:
    if s[i] == EscapedDollar:
      result.add '$'
    else:
      result.add s[i]
    inc i

proc parseQuoted(p: var Parser; key: string; keyLine: int) =
  let quote = p.text[p.i]
  inc p.i
  var value = ""
  var closed = false
  while p.i < p.text.len:
    let c = p.text[p.i]
    if c == quote:
      closed = true
      inc p.i
      break
    elif c == '\n':
      value.add '\n'
      inc p.i
      inc p.line
    elif quote == '"' and c == '\\':
      inc p.i
      if p.i >= p.text.len:
        break
      let e = p.text[p.i]
      case e
      of '\\': value.add '\\'
      of '"': value.add '"'
      of 'n': value.add '\n'
      of 'r': value.add '\r'
      of 't': value.add '\t'
      of '$': value.add EscapedDollar
      else:
        p.errors.add envError(eeSyntax, file = p.file, line = p.line,
                              key = key, detail = "unknown escape sequence")
        value.add e
      inc p.i
    else:
      value.add c
      inc p.i
  if not closed:
    p.errors.add envError(eeSyntax, file = p.file, line = keyLine,
                          key = key, detail = "unterminated quoted value")
    p.i = p.text.len
    return
  p.skipHorizontal()
  if p.i < p.text.len and p.text[p.i] == '#':
    p.skipLine()
  elif p.i < p.text.len and p.text[p.i] == '\n':
    inc p.i
    inc p.line
  elif p.i < p.text.len:
    p.addError(eeSyntax, detail = "trailing characters after quoted value",
               key = key)
    p.skipLine()
    return
  p.addEntry(key, value, keyLine, quote == '"')

proc parseUnquoted(p: var Parser; key: string; keyLine: int) =
  let start = p.i
  var e = p.i
  while e < p.text.len and p.text[e] != '\n':
    inc e
  var raw = substr(p.text, start, e - 1)
  var cut = -1
  var k = 0
  while k < raw.len:
    if raw[k] == '#' and k > 0 and (raw[k-1] == ' ' or raw[k-1] == '\t'):
      cut = k
      break
    inc k
  if cut >= 0:
    raw = substr(raw, 0, cut - 1)
  raw = raw.strip()
  var value = ""
  var j = 0
  while j < raw.len:
    if raw[j] == '\\' and j + 1 < raw.len and raw[j+1] == '$':
      value.add EscapedDollar
      inc j
    else:
      value.add raw[j]
    inc j
  p.i = e
  if p.i < p.text.len and p.text[p.i] == '\n':
    inc p.i
    inc p.line
  p.addEntry(key, value, keyLine, true)

proc parseOne(p: var Parser) =
  p.skipHorizontal()
  if p.i >= p.text.len: return
  if p.text[p.i] == '\n':
    inc p.i
    inc p.line
    return
  if p.text[p.i] == '#':
    p.skipLine()
    return
  if matchesWord(p.text, p.i, "export"):
    p.i += 6
    p.skipHorizontal()
  let keyLine = p.line
  let keyStart = p.i
  if p.i >= p.text.len or not isKeyStart(p.text[p.i]):
    p.addError(eeInvalidKey, detail = "key must start with a letter or _")
    p.skipLine()
    return
  while p.i < p.text.len and isKeyChar(p.text[p.i]):
    inc p.i
  let key = substr(p.text, keyStart, p.i - 1)
  if key.len > LoamMaxKey:
    p.addError(eeLimit, detail = "key exceeds 128 bytes", key = key)
    p.skipLine()
    return
  p.skipHorizontal()
  if p.i >= p.text.len or p.text[p.i] != '=':
    p.addError(eeSyntax, detail = "expected '='", key = key)
    p.skipLine()
    return
  inc p.i
  var j = p.i
  while j < p.text.len and (p.text[j] == ' ' or p.text[j] == '\t'):
    inc j
  if j < p.text.len and (p.text[j] == '\'' or p.text[j] == '"'):
    p.i = j
    p.parseQuoted(key, keyLine)
  else:
    p.parseUnquoted(key, keyLine)

proc parseEntriesText(text: string; file: string): Result[seq[ParsedEntry], seq[EnvError]] =
  if text.len > LoamMaxBytes:
    return err[seq[ParsedEntry], seq[EnvError]](@[envError(
      eeLimit, file = file, detail = "file exceeds 1 MiB")])
  var body = text
  if body.len >= 3 and ord(body[0]) == 0xEF and ord(body[1]) == 0xBB and
      ord(body[2]) == 0xBF:
    body = substr(body, 3, body.len - 1)
  var nul = -1
  var n = 0
  while n < body.len:
    if body[n] == char(0):
      nul = n
      break
    inc n
  if nul >= 0:
    var line = 1
    var k = 0
    while k < nul:
      if body[k] == '\n': inc line
      inc k
    return err[seq[ParsedEntry], seq[EnvError]](@[envError(
      eeSyntax, file = file, line = line, detail = "NUL byte is not allowed")])
  var normalized = ""
  var i = 0
  while i < body.len:
    if body[i] == '\r' and i + 1 < body.len and body[i+1] == '\n':
      normalized.add '\n'
      inc i
    else:
      normalized.add body[i]
    inc i
  var p = Parser(text: normalized, file: file, i: 0, line: 1,
                  entries: @[], keys: @[], errors: @[])
  while p.i < p.text.len:
    p.parseOne()
  if p.errors.len > 0:
    result = err[seq[ParsedEntry], seq[EnvError]](p.errors)
  else:
    result = ok[seq[ParsedEntry], seq[EnvError]](p.entries)

proc parseEntries*(text: string; file = ""): Result[seq[ParsedEntry], seq[EnvError]] =
  parseEntriesText(text, file)

proc parseKeys*(text: string; file = ""): Result[seq[string], seq[EnvError]] =
  case parseEntriesText(text, file)
  of Ok(entries):
    var keys: seq[string] = @[]
    var i = 0
    while i < entries.len:
      keys.add entries[i].key
      inc i
    result = ok[seq[string], seq[EnvError]](keys)
  of Err(e):
    result = err[seq[string], seq[EnvError]](e)

func findCharIn(s: string; start: int; c: char): int =
  var i = start
  while i < s.len:
    if s[i] == c: return i
    inc i
  result = -1

func findSubstring(s, needle: string; start = 0): int =
  if needle.len == 0: return start
  var i = start
  while i + needle.len <= s.len:
    var k = 0
    var hit = true
    while k < needle.len:
      if s[i+k] != needle[k]:
        hit = false
        break
      inc k
    if hit: return i
    inc i
  result = -1

func memoGet(memo: seq[tuple[key, value: string]]; key: string;
             found: var bool): string =
  result = ""
  var i = 0
  while i < memo.len:
    if memo[i].key == key:
      found = true
      return memo[i].value
    inc i
  found = false

func memoHas(memo: seq[tuple[key, value: string]]; key: string): bool =
  var i = 0
  while i < memo.len:
    if memo[i].key == key: return true
    inc i
  result = false

proc resolveKey(key: string; entries: seq[ParsedEntry]; base: Env;
                stack: var seq[string];
                memo: var seq[tuple[key, value: string]];
                errors: var seq[EnvError]): string

proc resolveText(s: string; entry: ParsedEntry; entries: seq[ParsedEntry];
                 base: Env; stack: var seq[string];
                 memo: var seq[tuple[key, value: string]];
                 errors: var seq[EnvError]): string =
  result = ""
  var i = 0
  while i < s.len:
    if s[i] == '$' and i + 1 < s.len and s[i+1] == '{':
      let close = findCharIn(s, i + 2, '}')
      if close < 0:
        errors.add envError(eeSyntax, file = entry.file, line = entry.line,
                            key = entry.key,
                            detail = "unterminated interpolation")
        i = s.len
      else:
        let inner = substr(s, i + 2, close - 1)
        let sep = findSubstring(inner, ":-")
        var name = inner
        var def = ""
        var hasDefault = false
        if sep >= 0:
          name = substr(inner, 0, sep - 1)
          def = substr(inner, sep + 2, inner.len - 1)
          hasDefault = true
        if not validKey(name):
          errors.add envError(eeInvalidKey, file = entry.file,
                              line = entry.line, key = entry.key,
                              detail = "invalid interpolation variable")
        elif has(base, name) or findEntryIndex(entries, name) >= 0:
          result.add resolveKey(name, entries, base, stack, memo, errors)
        elif hasDefault:
          result.add replaceSentinel(def)
        else:
          errors.add envError(eeMissingVar, file = entry.file,
                              line = entry.line, key = entry.key,
                              detail = "missing " & name)
        i = close + 1
    else:
      result.add s[i]
      inc i

proc resolveKey(key: string; entries: seq[ParsedEntry]; base: Env;
                stack: var seq[string];
                memo: var seq[tuple[key, value: string]];
                errors: var seq[EnvError]): string =
  if has(base, key):
    case getString(base, key)
    of Ok(v): return v
    of Err(_): return ""
  if memoHas(memo, key):
    var found = false
    return memoGet(memo, key, found)
  let idx = findEntryIndex(entries, key)
  if idx < 0:
    return ""
  if containsString(stack, key):
    var chain = ""
    var i = 0
    while i < stack.len:
      if chain.len > 0: chain.add " -> "
      chain.add stack[i]
      inc i
    chain.add " -> "
    chain.add key
    errors.add envError(eeCycle, file = entries[idx].file,
                        line = entries[idx].line, key = entries[idx].key,
                        detail = chain)
    return ""
  if not entries[idx].interpolate:
    result = replaceSentinel(entries[idx].value)
    memo.add (key: key, value: result)
    return
  stack.add key
  result = resolveText(entries[idx].value, entries[idx], entries, base,
                       stack, memo, errors)
  stack.setLen(stack.len - 1)
  result = replaceSentinel(result)
  memo.add (key: key, value: result)

proc resolveEntries*(entries: seq[ParsedEntry]; base: Env): Result[Env, seq[EnvError]] =
  var errors: seq[EnvError] = @[]
  var memo: seq[tuple[key, value: string]] = @[]
  var stack: seq[string] = @[]
  var env = emptyEnv()
  var i = 0
  while i < entries.len:
    let value = resolveKey(entries[i].key, entries, base, stack, memo, errors)
    env.addFileEntry(entries[i].key, value, entries[i].file, entries[i].line)
    inc i
  if errors.len > 0:
    result = err[Env, seq[EnvError]](errors)
  else:
    result = ok[Env, seq[EnvError]](env)

proc parseEnv*(text: string; base = emptyEnv(); file = ""): Result[Env, seq[EnvError]] =
  ## Parse in-memory text into file entries. `base` is the precedence layer
  ## used by interpolation; it is not merged into the returned Env.
  case parseEntriesText(text, file)
  of Ok(entries):
    result = resolveEntries(entries, base)
  of Err(e):
    result = err[Env, seq[EnvError]](e)

proc validate*(env: Env; exampleText: string; exampleFile = ".env.example"): seq[EnvError] =
  ## Check required keys and unexpected file keys. Values are not compared.
  result = @[]
  case parseKeys(exampleText, exampleFile)
  of Ok(exampleKeys):
    var i = 0
    while i < exampleKeys.len:
      if not has(env, exampleKeys[i]):
        result.add envError(eeMissingKey, file = exampleFile,
                            key = exampleKeys[i])
      inc i
    let files = fileKeys(env)
    i = 0
    while i < files.len:
      if not containsString(exampleKeys, files[i]):
        let origin = originOf(env, files[i])
        result.add envError(eeUnexpectedKey, file = origin.file,
                            line = origin.line, key = files[i])
      inc i
  of Err(e):
    result = e

func repr*(entry: ParsedEntry): string =
  ## Safe debug representation for the advanced parser type.
  result = "ParsedEntry(" & entry.key & ")"
