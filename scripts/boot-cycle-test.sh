#!/usr/bin/env bash
# Ghost Mirror — VZ start/stop cycle test (App Store grade).
# 8 GB Mac → 3 cycles · 16 GB Mac → 5 cycles (scaled between).
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP_CLI="${ROOT}/Ghost Mirror.app/Contents/MacOS/ghost-mirror-cli"
BUILD_CLI="${ROOT}/.build/release/ghost-mirror-cli"
UUID="${2:-}"

if [[ -x "$APP_CLI" ]]; then
  CLI="$APP_CLI"
elif [[ -x "$BUILD_CLI" ]]; then
  echo "Build app bundle first (VZ needs signed CLI): ./scripts/build.sh --release" >&2
  exit 1
else
  echo "Build first: cd ${ROOT} && ./scripts/build.sh --release" >&2
  exit 1
fi

host_gb() {
  sysctl -n hw.memsize | awk '{printf "%d\n", ($1 + 512*1024*1024) / (1024*1024*1024)}'
}

default_cycles() {
  local gb="$1"
  local n=$(( (gb * 5 + 8) / 16 ))
  if [[ "$n" -lt 3 ]]; then n=3; fi
  if [[ "$n" -gt 5 ]]; then n=5; fi
  echo "$n"
}

CYCLES_ARG="${1:-auto}"
HOST_GB="$(host_gb)"
if [[ "$CYCLES_ARG" == "auto" || -z "$CYCLES_ARG" ]]; then
  CYCLES="$(default_cycles "$HOST_GB")"
else
  CYCLES="$CYCLES_ARG"
fi

kill_vm() {
  pkill -9 -f ghost-mirror-cli 2>/dev/null || true
  pkill -9 -f VirtualMachine 2>/dev/null || true
  pkill -9 -f GhostMirror 2>/dev/null || true
  sleep 2
}

vm_process_running() {
  pgrep -f VirtualMachine >/dev/null 2>&1
}

if [[ ! -x "$CLI" ]]; then
  echo "Missing signed CLI — run: cd ${ROOT} && ./scripts/build.sh --release" >&2
  exit 1
fi

if [[ -z "$UUID" ]]; then
  UUID=$("$CLI" list 2>/dev/null | awk -F'\t' 'NR==1 {print $1}')
fi

if [[ -z "$UUID" ]]; then
  echo "No mirror found — create one in the app first." >&2
  exit 1
fi

INSTALL_MODE=0
if "$CLI" list 2>/dev/null | grep "$UUID" | grep -q needs-install; then
  INSTALL_MODE=1
fi
if [[ "$INSTALL_MODE" -eq 1 ]]; then
  WAIT_SEC=90
  MODE_LABEL="install"
else
  WAIT_SEC=45
  MODE_LABEL="run"
fi

echo ""
echo "============================================"
echo "  Ghost Mirror — ${CYCLES}× boot cycle test"
echo "  Host: ${HOST_GB} GB RAM (${CYCLES} cycles = App Store grade on this host)"
echo "  Mode: ${MODE_LABEL} · wait ${WAIT_SEC}s per cycle"
echo "  Mirror: ${UUID}"
echo "  $(date)"
echo "============================================"
echo ""

kill_vm
purge 2>/dev/null || true
sleep 1

echo "── Preflight ──"
if ! "$CLI" diagnose "$UUID"; then
  echo ""
  echo "Preflight failed — free RAM or fix items above before boot test." >&2
  exit 1
fi
echo ""

PASS=0
FAIL=0

for i in $(seq 1 "$CYCLES"); do
  echo "── Cycle ${i}/${CYCLES} ──"
  OUT=$(mktemp)
  if "$CLI" boot-smoke "$UUID" >"$OUT" 2>&1; then
    if grep -q "BOOT_SMOKE_OK" "$OUT"; then
      echo "  PASS  boot-smoke OK (cycle ${i})"
      PASS=$((PASS + 1))
    else
      echo "  FAIL  cycle ${i} — missing BOOT_SMOKE_OK" >&2
      cat "$OUT" >&2
      FAIL=$((FAIL + 1))
    fi
  else
    echo "  FAIL  cycle ${i} — boot-smoke exited non-zero" >&2
    cat "$OUT" >&2
    FAIL=$((FAIL + 1))
  fi
  kill_vm
  rm -f "$OUT"
done

echo ""
echo "============================================"
if [[ "$FAIL" -eq 0 ]]; then
  echo "  APP STORE BOOT TEST: PASS (${PASS}/${CYCLES})"
  EXIT=0
else
  echo "  APP STORE BOOT TEST: FAIL (${PASS}/${CYCLES} passed, ${FAIL} failed)"
  EXIT=1
fi
echo "============================================"
echo ""

exit "$EXIT"
