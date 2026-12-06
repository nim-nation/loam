import std/syncio
import loam/boot
import ./harness

proc writeEnv(name, text: string): string =
  result = "nimcache/loam-boot-" & name & ".env"
  discard tryWriteFile(result, text)

# The successful boot path: load once, then unwrap the typed getters.
let ok = writeEnv("ok", "LOAM_BOOT_NAME=loam\nLOAM_BOOT_PORT=9123\n")
let env = loadOrExit(@[ok])
eqStr(env.getString("LOAM_BOOT_NAME", "").valueOrExit(), "loam", "loadOrExit parses")
eqInt(int(env.getPort("LOAM_BOOT_PORT", 0'u16).valueOrExit()), 9123, "valueOrExit unwraps")

# A default still travels through the same Result.
eqBool(env.getBool("LOAM_BOOT_DEBUG", false).valueOrExit(), false, "valueOrExit keeps defaults")

# `failEnv` is process policy, so its exit path is not exercised in-process.
# It only prints the same safe `$EnvError` the assertions above rely on.
finish()