## rin — set a timer, get a notification
## usage: rin <minutes> [message...]

import std/[os, posix, strutils, strformat, tables]
import pkg/ybus/client/unix_sync
import ./notifications

const Version {.strdefine.} = "dev"

# ── Embedded alarm WAV ──────────────────────────────────────────────
const alarmWav = staticRead("../alarm.wav")

# ── PulseAudio simple API ──────────────────────────────────────────
type
  PaSampleFormat {.size: sizeof(cint).} = enum
    PA_SAMPLE_S16LE = 3

  PaSampleSpec {.importc: "pa_sample_spec", header: "<pulse/simple.h>".} = object
    format: PaSampleFormat
    rate: uint32
    channels: uint8

  PaSimple = pointer

const libpulse = "libpulse-simple.so.0"

proc pa_simple_new(
  server: cstring,
  name: cstring,
  dir: cint,
  dev: cstring,
  stream_name: cstring,
  ss: ptr PaSampleSpec,
  map: pointer,
  attr: pointer,
  error: ptr cint,
): PaSimple {.importc, dynlib: libpulse.}

proc pa_simple_write(
  s: PaSimple, data: pointer, bytes: csize_t, error: ptr cint
): cint {.importc, dynlib: libpulse.}

proc pa_simple_drain(s: PaSimple, error: ptr cint): cint {.importc, dynlib: libpulse.}
proc pa_simple_free(s: PaSimple) {.importc, dynlib: libpulse.}

proc playAlarm() =
  var ss = PaSampleSpec(format: PA_SAMPLE_S16LE, rate: 44100, channels: 2)
  var err: cint
  let pa = pa_simple_new(nil, "rin", 1, nil, "alarm", addr ss, nil, nil, addr err)
  if pa == nil:
    return
  # WAV header is 44 bytes; skip it
  let pcm = alarmWav[44 ..^ 1]
  discard pa_simple_write(pa, unsafeAddr pcm[0], pcm.len.csize_t, addr err)
  discard pa_simple_drain(pa, addr err)
  pa_simple_free(pa)

# ── D-Bus notifications ───────────────────────────────────────────
proc notify(
    summary, body: string,
    useSymbolicIcon: bool = defined(rinUseSymbolicNotificationIcon),
) =
  let client = newBusClient()
  client.connect()

  #!fmt: off
  discard client.notify(
    #[ app_name= ]# "rin",
    #[ replaces_id= ]# 0,
    #[ app_icon= ]# (if useSymbolicIcon: "alarm-symbolic" else: ""),
    #[ summary= ]# summary,
    #[ body= ]# body,
    #[ actions= ]# newSeq[string](0),
    #[ hints= ]# initTable[string, Variant](),
    #[ expire_timeout= ]# 5000'i32
  )
  #!fmt: on

# ── Main ───────────────────────────────────────────────────────────
proc main() =
  let args = commandLineParams()

  if args.len > 0 and args[0] in ["-v", "--version"]:
    echo "rin " & Version
    quit(0)

  if args.len == 0:
    echo "usage: rin <minutes> [message...]"
    quit(1)

  var minutes: int
  try:
    minutes = parseInt(args[0])
  except:
    echo "error: first argument must be a number of minutes"
    quit(1)

  let msg =
    if args.len > 1:
      args[1 ..^ 1].join(" ")
    else:
      &"{minutes} minute timer is up!"

  let pid = fork()
  if pid < 0:
    echo "error: fork failed"
    quit(1)
  elif pid > 0:
    echo &"timer set for {minutes}m (pid {pid})"
    quit(0)
  else:
    discard setsid()
    sleep(minutes * 60 * 1000)
    notify("Timer", msg)
    playAlarm()

main()
