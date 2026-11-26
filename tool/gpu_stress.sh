#!/usr/bin/env bash
# Reproduce the Linux UI freeze (Mesa GL deadlock between GTK compositing and
# Flutter's raster thread) and compare workarounds.
#
# Runs integration_test/stress/gpu_stress.dart (via flutter run) ON THE REAL DISPLAY (a window
# appears; don't use the app meanwhile) once per configuration and run. A
# watchdog declares a freeze when the app's main thread makes no progress
# (no context switches) for --hang-secs; it then records thread states, kills
# the app and moves on. A summary table is printed at the end.
#
# Usage: tool/gpu_stress.sh [--minutes N] [--runs K] [--dir PHOTOS] [--hang-secs S] [--xvfb] [CONFIG...]
#   CONFIG: default | ccs | nothread | skia | nvidia   (default: default + ccs)
#     default   as shipped (Impeller GLES on Mesa, runner sets INTEL_DEBUG=noccs)
#     ccs       CCS compression back on (TB_KEEP_CCS=1): the iris aux-map
#               deadlock the runner works around; should freeze
#     nothread  GALLIUM_THREAD=0 (Mesa threaded context off)
#     skia      Skia renderer instead of Impeller
#     nvidia    render on the NVIDIA GPU (PRIME offload)
#   --dir     folder of photos to browse (default: 150 generated photos)
#   --xvfb    run on a virtual display (llvmpipe; only to check this script)
#   --max-rss-gb  stop a run when the app uses more memory than this
#             (default 8), so the system never runs low on memory

set -u
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
MINUTES=5
RUNS=1
DIR=""
HANG_SECS=10
MAX_RSS_GB=8
XVFB=0
CONFIGS=()
while [ $# -gt 0 ]; do
  case "$1" in
    --minutes) MINUTES="$2"; shift ;;
    --runs) RUNS="$2"; shift ;;
    --dir) DIR="$2"; shift ;;
    --hang-secs) HANG_SECS="$2"; shift ;;
    --max-rss-gb) MAX_RSS_GB="$2"; shift ;;
    --xvfb) XVFB=1 ;;
    -h|--help) sed -n '2,22p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    default|ccs|nothread|skia|nvidia) CONFIGS+=("$1") ;;
    *) echo "unknown argument: $1" >&2; exit 2 ;;
  esac
  shift
done
[ ${#CONFIGS[@]} -gt 0 ] || CONFIGS=(default ccs)
if [ $XVFB -eq 0 ] && [ -z "${WAYLAND_DISPLAY:-}${DISPLAY:-}" ]; then
  echo "no display: run from your desktop session (or --xvfb to test the script)" >&2
  exit 2
fi

APP_PATTERN="build/linux/x64/debug/bundle/tile_boss$"
# The stress test rebuilds the same debug bundle a `flutter run` session runs
# from; replacing it under a running app can break that app. Never touch it:
# refuse to start instead.
if others="$(pgrep -f "$APP_PATTERN")"; then
  echo "Tile Boss debug build is already running (pid $(echo $others | tr '\n' ' ')): close it first." >&2
  echo "This script rebuilds the same bundle and never stops processes it did not start." >&2
  exit 3
fi
OUT="$(mktemp -d -t tile-boss-gpu-stress-XXXX)"
RESULTS=()

config_env() {
  case "$1" in
    default) echo "" ;;
    ccs) echo "TB_KEEP_CCS=1" ;;
    nothread) echo "GALLIUM_THREAD=0" ;;
    skia) echo "" ;; # renderer flag, see run_flags
    nvidia) echo "__NV_PRIME_RENDER_OFFLOAD=1 __GLX_VENDOR_LIBRARY_NAME=nvidia __EGL_VENDOR_LIBRARY_FILENAMES=/usr/share/glvnd/egl_vendor.d/10_nvidia.json" ;;
  esac
}

# Extra `flutter run` flags per configuration. (`flutter run`, not
# `flutter test`: the latter overwrites FLUTTER_ENGINE_SWITCHES, so the
# renderer could not be chosen.)
run_flags() {
  case "$1" in
    skia) echo "--no-enable-impeller" ;;
    *) echo "" ;;
  esac
}

ctxt() { awk '/ctxt_switches/ {s += $2} END {print s+0}' "/proc/$1/task/$1/status" 2>/dev/null; }

# True if $1 is a descendant of $2. The test app must be found this way:
# the same binary may also be running as the user's own `flutter run`
# instance, which this script must never watch or kill.
descends_from() {
  local p="$1"
  while [ -n "$p" ] && [ "$p" -gt 1 ]; do
    [ "$p" = "$2" ] && return 0
    p="$(awk '/^PPid:/ {print $2}' "/proc/$p/status" 2>/dev/null)"
  done
  return 1
}

# The test app started by our own flutter test (newest matching descendant).
our_app() {
  local pid
  for pid in $(pgrep -f "$APP_PATTERN" | sort -rn); do
    descends_from "$pid" "$FLUTTER_PID" && { echo "$pid"; return; }
  done
}

# Kill only what this script started: the flutter test process tree.
kill_tree() {
  local child
  for child in $(pgrep -P "$1"); do kill_tree "$child"; done
  kill -9 "$1" 2>/dev/null
}

stop_ours() {
  [ -n "${FLUTTER_PID:-}" ] && kill_tree "$FLUTTER_PID"
  FLUTTER_PID=""
  sleep 1
}
trap 'stop_ours; exit 130' INT TERM

run_one() {
  local config="$1" run="$2"
  local log="$OUT/${config}_${run}.log"
  local envs; envs="$(config_env "$config")"
  local defines=(--dart-define="TB_STRESS_SECONDS=$((MINUTES * 60))")
  [ -n "$DIR" ] && defines+=(--dart-define="TB_STRESS_DIR=$DIR")
  local wrap=()
  [ $XVFB -eq 1 ] && wrap=(env -u WAYLAND_DISPLAY GDK_BACKEND=x11 xvfb-run -a -s "-screen 0 1600x1000x24")

  local flags; flags="$(run_flags "$config")"
  (cd "$ROOT/app" && env $envs "${wrap[@]}" flutter run -d linux -t integration_test/stress/gpu_stress.dart \
    $flags "${defines[@]}" </dev/null) >"$log" 2>&1 &
  FLUTTER_PID=$!
  disown "$FLUTTER_PID" 2>/dev/null # no "Killed" job notice when we stop it

  # Wait for the app (the first run also builds it).
  local app="" waited=0
  while [ -z "$app" ] && kill -0 "$FLUTTER_PID" 2>/dev/null && [ $waited -lt 600 ]; do
    sleep 1; waited=$((waited + 1)); app="$(our_app)"
  done
  if [ -z "$app" ]; then
    echo "ERROR: app did not start (log: $log)"
    RESULTS+=("$config|$run|error|-|-|app did not start")
    return
  fi

  local started=$SECONDS last last_change=$SECONDS now verdict="" detail=""
  last="$(ctxt "$app")"
  while :; do
    sleep 1
    # `flutter run` stays resident after the scenario: finish on its marker.
    if grep -q "STRESS done" "$log"; then verdict="ok"; break; fi
    if grep -qE "Test failed|Some tests failed|\[E\]$" "$log"; then
      verdict="test-error"; detail="scenario failed, see log"
      break
    fi
    if ! kill -0 "$FLUTTER_PID" 2>/dev/null; then
      verdict="exited"; detail="see log"
      break
    fi
    if [ ! -d "/proc/$app" ]; then
      verdict="crash"; detail="app process vanished"
      break
    fi
    local rss_kb; rss_kb="$(awk '/^VmRSS/{print $2}' "/proc/$app/status" 2>/dev/null)"
    if [ "${rss_kb:-0}" -gt $((MAX_RSS_GB * 1024 * 1024)) ]; then
      verdict="memory"; detail="RSS $((rss_kb / 1024)) MB > ${MAX_RSS_GB} GB, stopped"
      break
    fi
    now="$(ctxt "$app")"
    if [ "$now" != "$last" ]; then last="$now"; last_change=$SECONDS; fi
    if [ $((SECONDS - last_change)) -ge "$HANG_SECS" ]; then
      verdict="FREEZE"
      {
        echo "=== freeze detected after $((last_change - started))s; thread states:"
        for t in /proc/$app/task/*; do
          printf '%s %-16s %s %s\n' "$(basename "$t")" "$(cat "$t/comm")" "$(awk '{print $3}' "$t/stat")" "$(cat "$t/wchan" 2>/dev/null)"
        done
      } >>"$log"
      detail="main thread stuck in $(cat "/proc/$app/task/$app/wchan" 2>/dev/null)"
      break
    fi
  done
  local secs=$((SECONDS - started))
  [ "$verdict" = "FREEZE" ] && secs=$((last_change - started))
  local rounds; rounds="$(grep -o 'STRESS round=[0-9]*' "$log" | tail -1 | cut -d= -f2)"
  local renderer; renderer="$(grep -o 'STRESS renderer=[a-z]*' "$log" | head -1 | cut -d= -f2)"
  echo "$verdict after ${secs}s, ${rounds:-0} rounds, ${renderer:-?} ${detail:+($detail)}"
  RESULTS+=("$config|$run|$verdict|$secs|${rounds:-0}|${renderer:-?} ${detail}")
  stop_ours
}

echo "Logs: $OUT"
for c in "${CONFIGS[@]}"; do
  for r in $(seq 1 "$RUNS"); do run_one "$c" "$r"; done
done

echo
echo "Summary (freeze = main thread without progress for ${HANG_SECS}s):"
printf '  %-9s %-4s %-7s %7s %7s  %s\n' config run result seconds rounds notes
for row in "${RESULTS[@]}"; do
  IFS='|' read -r c r v s n note <<<"$row"
  printf '  %-9s %-4s %-7s %7s %7s  %s\n' "$c" "$r" "$v" "$s" "$n" "$note"
done
