import std/[syncio, result, strutils]
import loam
import ./harness

proc expectValue(text, key, want, what: string) =
  case parseEnv(text)
  of Ok(env):
    case getString(env, key)
    of Ok(v): eqStr(v, want, what)
    of Err(e): check(false, what & " missing: " & $e)
  of Err(es):
    var msg = ""
    var i = 0
    while i < es.len:
      if i > 0: msg.add "; "
      msg.add $es[i]
      inc i
    check(false, what & " parse failed: " & msg)

proc expectKind(text: string; kind: EnvErrorKind; what: string) =
  case parseEnv(text)
  of Ok(_):
    check(false, what & " expected an error")
  of Err(es):
    var found = false
    var i = 0
    while i < es.len:
      if es[i].kind == kind: found = true
      inc i
    check(found, what)

let bom = "" & char(239) & char(187) & char(191)

# G1: BOM, CRLF, LF
expectValue(bom & "A=1\r\nB=2\r\n", "A", "1", "G1 BOM/CRLF A")
expectValue(bom & "A=1\r\nB=2\r\n", "B", "2", "G1 BOM/CRLF B")
expectKind("A=1\nB=" & char(0) & "x\n", eeSyntax, "G1 NUL rejected")

# G2: blank lines and comments
expectValue("# full line\n\nA=1\n", "A", "1", "G2 comments")

# G3: export
expectValue("export A=1\n", "A", "1", "G3 export")
expectValue("exportFOO=1\n", "exportFOO", "1", "G3 export prefix is a key")
expectKind("export\n", eeSyntax, "G3 export without key")

# G4: keys
# G12: separators and malformed assignments
expectKind("1A=1\n", eeInvalidKey, "G4 invalid key start")
expectKind("A-B=1\n", eeSyntax, "G4 invalid key character")
expectKind("A: 1\n", eeSyntax, "G12 YAML separator rejected")
expectKind("A\n", eeSyntax, "G12 bare key rejected")
expectKind("=1\n", eeInvalidKey, "G12 empty key rejected")
expectValue("A=1\n", "A", "1", "G4 short key is valid")

# G5: spaces around =
expectValue("  A = 1  \n", "A", "1", "G5 spaces around equals")

# G6: empty value
expectValue("A=\n", "A", "", "G6 empty value")

# G7: unquoted values, comments, hashes
expectValue("A=hello world\n", "A", "hello world", "G7 spaces preserved")
expectValue("A=value # comment\n", "A", "value", "G7 inline comment")
expectValue("A=value#comment\n", "A", "value#comment", "G7 hash without space")
expectValue("A= # comment\n", "A", "", "G7 empty plus comment")
expectValue("A=#frag\n", "A", "#frag", "G7 leading hash is literal")

# G8: single quotes are literal and multiline
expectValue("A='x y # $z\\n'\n", "A", "x y # $z\\n", "G8 single quotes literal")
expectValue("A='line1\nline2'\n", "A", "line1\nline2", "G8 single multiline")

# G9: double quotes and escapes
expectValue("A=\"a\\nb\\t\\\"c\\\" \\$x\"\n", "A",
            "a\nb\t\"c\" $x", "G9 double escapes")
expectKind("A=\"bad\\q\"\n", eeSyntax, "G9 unknown escape")

# G10: trailing characters after a quote
expectKind("A=\"x\" junk\n", eeSyntax, "G10 trailing after quote")

# G11: duplicate key in one file
expectKind("A=1\nA=2\n", eeDuplicateKey, "G11 duplicate key")

# G13: key length limit
var longKey = ""
var i = 0
while i < 129:
  longKey.add 'A'
  inc i
expectKind(longKey & "=1\n", eeLimit, "G13 key length limit")

# G15: quoted whitespace is preserved
expectValue("A=\" x \"\n", "A", " x ", "G15 quoted whitespace")

# G16: lone CR is preserved; CRLF is a newline
expectValue("A=x\ry\n", "A", "x\ry", "G16 lone CR")
expectValue("A=x\r\nB=y\r\n", "B", "y", "G16 CRLF")

# G17: Unicode values
expectValue("A=café\n", "A", "café", "G17 unicode value")

# G18: no trailing newline
expectValue("A=1", "A", "1", "G18 no trailing newline")

# G19: escaped dollar without quotes
expectValue("A=\\$HOME\n", "A", "$HOME", "G19 escaped dollar")

# G14: garbage after export / invalid line
expectKind("export A\n", eeSyntax, "G14 export without equals")

# G20: errors never include the value
case parseEnv("A=\"TOP_SECRET_123\n")
of Ok(_): check(false, "G20 expected an error")
of Err(es):
  check(es.len > 0, "G20 produced an error")
  let errText = $es[0]
  check(not errText.contains("TOP_SECRET_123"), "G20 error hides the value")

# Empty input and BOM-only input are valid empty environments
case parseEnv("")
of Ok(e): eqInt(e.keys().len, 0, "G1 empty env")
of Err(_): check(false, "G1 empty input should parse")
case parseEnv(bom)
of Ok(e): eqInt(e.keys().len, 0, "G1 BOM-only env")
of Err(_): check(false, "G1 BOM-only input should parse")

# A second equals is part of the value
expectValue("A==b\n", "A", "=b", "G5 equals in value")

# Double-quoted multiline with a real newline
expectValue("A=\"line1\nline2\"\n", "A", "line1\nline2", "G9 double multiline")

# Line numbers survive multiline quoted values
case parseEnv("A=1\nB=\"unterminated\n")
of Ok(_): check(false, "G9 unterminated should fail")
of Err(es):
  check(es.len > 0, "G9 unterminated has an error")
  eqInt(es[0].line, 2, "G9 unterminated line")
# G13: file size limit
var big = "A="
while big.len <= LoamMaxBytes:
  big.add 'x'
expectKind(big, eeLimit, "G13 file size limit")
finish()