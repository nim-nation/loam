import std/[syncio, result, assertions, strutils, repr]
import loam
import ./harness

proc parseError(text: string): string =
  result = ""
  case parseEnv(text)
  of Ok(_): result = ""
  of Err(es):
    var i = 0
    while i < es.len:
      if i > 0: result.add "; "
      result.add $es[i]
      inc i

let quoteErr = parseError("LOAM_SECRET=\"TOP_SECRET_123\n")
check(quoteErr.len > 0, "unterminated quote fails")
check(not quoteErr.contains("TOP_SECRET_123"), "syntax error hides the value")

let dupErr = parseError("LOAM_SECRET=TOP_SECRET_123\nLOAM_SECRET=other\n")
check(dupErr.len > 0, "duplicate fails")
check(not dupErr.contains("TOP_SECRET_123"), "duplicate error hides the value")

case parseEnv("LOAM_SECRET=TOP_SECRET_123\n")
of Ok(env):
  let safe = repr(env)
  check(safe.contains("Env("), "repr names the type")
  check(not safe.contains("TOP_SECRET_123"), "repr hides the value")
  case getInt(env, "LOAM_SECRET")
  of Ok(_): check(false, "secret is not an integer")
  of Err(e):
    check(not ($e).contains("TOP_SECRET_123"), "typed error hides the value")
of Err(_): check(false, "valid assignment should parse")

case parseEnv("LOAM_SECRET=TOP_SECRET_123\n")
of Ok(env):
  let example = "LOAM_SECRET=\n"
  let problems = validate(env, example)
  check(problems.len == 0, "validate does not echo values")
of Err(_): check(false, "valid assignment should parse")

case parseEntries("LOAM_SECRET=TOP_SECRET_123\n")
of Ok(entries):
  check(not repr(entries[0]).contains("TOP_SECRET_123"),
        "ParsedEntry repr hides the value")
of Err(_): check(false, "ParsedEntry parse failed")

finish()