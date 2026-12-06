import std/[syncio, result, assertions, envvars]
import loam
import ./harness

proc mustEnv(text: string): Env =
  case parseEnv(text)
  of Ok(env): result = env
  of Err(es):
    raiseAssert("parse failed: " & $es[0])

proc expectVal(text: string; base: Env; key, want, what: string) =
  case parseEnv(text, base)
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

proc expectKind(text: string; base: Env; kind: EnvErrorKind; what: string) =
  case parseEnv(text, base)
  of Ok(_):
    check(false, what & " expected an error")
  of Err(es):
    var found = false
    var i = 0
    while i < es.len:
      if es[i].kind == kind: found = true
      inc i
    check(found, what)

let base = mustEnv("A=process\n")

# I1: ${VAR}
expectVal("B=${A}\n", base, "B", "process", "I1 reference")
expectVal("B=${A}!\n", base, "B", "process!", "I1 reference with suffix")

# I2: ${VAR:-default}
expectVal("B=${MISSING:-fallback}\n", base, "B", "fallback", "I2 default")
expectVal("B=${MISSING:-}\n", base, "B", "", "I2 empty default")
expectVal("B=${MISSING:-a:-b}\n", base, "B", "a:-b", "I2 default keeps :-")

# I3: single quotes do not interpolate
expectVal("B='${A}'\n", base, "B", "${A}", "I3 single quote literal")

# I4: bare $VAR is literal
expectVal("B=$A\n", base, "B", "$A", "I4 bare dollar literal")

# I5: escaped dollar
expectVal("B=\\$A\n", base, "B", "$A", "I5 escaped dollar unquoted")
expectVal("B=\"\\$A\"\n", base, "B", "$A", "I5 escaped dollar double")

# I6: forward references inside the file
expectVal("B=${C}\nC=later\n", emptyEnv(), "B", "later", "I6 forward reference")

# I7: missing variable
expectKind("B=${MISSING}\n", base, eeMissingVar, "I7 missing variable")
expectKind("B=${1BAD}\n", base, eeInvalidKey, "I7 invalid variable name")
expectKind("B=${A\n", base, eeSyntax, "I7 unterminated interpolation")

# I8: cycle
expectKind("A=${B}\nB=${A}\n", emptyEnv(), eeCycle, "I8 cycle")

# I9: no command substitution
expectVal("B=$(whoami)\n", base, "B", "$(whoami)", "I9 no command substitution")

# Process precedence during interpolation
expectVal("A=file\nB=${A}\n", base, "B", "process", "I6 process wins interpolation")

# A value from the process is literal, not re-interpolated
try:
  putEnv("LOAM_TEST_LITERAL", "${LOAM_TEST_RAW}")
  putEnv("LOAM_TEST_RAW", "raw")
except:
  discard
let base2 = processEnv()
expectVal("C=${LOAM_TEST_LITERAL}\n", base2, "C", "${LOAM_TEST_RAW}",
          "I6 process values are literal")
try:
  delEnv("LOAM_TEST_LITERAL")
  delEnv("LOAM_TEST_RAW")
except:
  discard

expectVal("B=\"${MISSING:-a #b}\"\n", base, "B", "a #b", "I2 default hash in double quotes")
expectVal("B=${MISSING:-\\$X}\n", base, "B", "$X", "I2 default escaped dollar")
finish()