## loam umbrella.
##
## `import loam` gives the core: grammar, interpolation, file loading, the
## immutable `Env` and typed getters. It never reads `.env` automatically:
## an application calls `loadEnv(...)` at boot, explicitly.
##
## `import loam/schema` is opt-in and adds contracts, typed keys and
## `.env.example` generation on top of this core.
##
## `import loam/boot` is opt-in and adds the process-exit boot policy
## (`loadOrExit`, `valueOrExit`) for executables. The core never quits.

import loam/errors
import loam/values
import loam/parse
import loam/load

export errors
export values
export parse
export load