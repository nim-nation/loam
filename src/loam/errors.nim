## loam/errors — configuration failures as values.
##
## Errors carry the file, line and key, never the value. A syntax error in
## DATABASE_URL must not print the URL, and a failed integer parse must not
## echo the secret that happened to be there.

type
  EnvErrorKind* = enum
    eeIo,           ## the file could not be read or written
    eeMissingFile,  ## an explicitly required file does not exist
    eeSyntax,       ## the .env grammar was violated
    eeLimit,        ## file/key size limit
    eeDuplicateKey, ## the same key appears twice in one file
    eeInvalidKey,   ## the key is not [A-Za-z_][A-Za-z0-9_]*
    eeMissingVar,   ## ${VAR} has no value and no default
    eeCycle,        ## ${A} -> ${B} -> ${A}
    eeMissingKey,   ## a required key is absent
    eeUnexpectedKey,## a file key is not in .env.example / the contract
    eeInvalidValue  ## the value does not parse for the requested type

  EnvError* = object
    kind*: EnvErrorKind
    file*: string   ## source file, empty for in-memory parses
    line*: int      ## 1-based; 0 when unknown
    key*: string    ## the key involved, when one is responsible
    detail*: string ## safe context; never the value

func message*(e: EnvError): string =
  ## A short, stable description. `detail` is deliberately separate: it is
  ## diagnostics, not the error's identity.
  case e.kind
  of eeIo: "I/O error"
  of eeMissingFile: "file not found"
  of eeSyntax: "invalid .env syntax"
  of eeLimit: "limit exceeded"
  of eeDuplicateKey: "duplicate key"
  of eeInvalidKey: "invalid key"
  of eeMissingVar: "missing interpolation variable"
  of eeCycle: "interpolation cycle"
  of eeMissingKey: "missing required key"
  of eeUnexpectedKey: "unexpected key"
  of eeInvalidValue: "invalid value"

func `$`*(e: EnvError): string =
  ## `file:line key: message (detail)`. The value is never part of it.
  result = ""
  if e.file.len > 0:
    result.add e.file
  if e.line > 0:
    if result.len > 0: result.add ":"
    result.add $e.line
  if e.key.len > 0:
    if result.len > 0: result.add " "
    result.add e.key
  if result.len > 0: result.add ": "
  result.add message(e)
  if e.detail.len > 0:
    result.add " ("
    result.add e.detail
    result.add ")"

func envError*(kind: EnvErrorKind; file = ""; line = 0; key = "";
               detail = ""): EnvError =
  EnvError(kind: kind, file: file, line: line, key: key, detail: detail)