#!/usr/bin/env bash
# Ghost Mirror — post-reboot scan (Mac + local VM only)
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
FAIL=0

pass() { echo "  OK   $1"; }
fail() { echo "  FAIL $1"; FAIL=$((FAIL + 1)); }
warn() { echo "  WARN $1"; }

echo ""
echo "============================================"
echo "  Ghost Mirror — post-reboot scan"
echo "  $(date)"
echo "============================================"
echo ""

echo "── Mac ──"
if [[ -x "${ROOT}/Ghost Mirror.app/Contents/MacOS/GhostMirror" ]] || [[ -x "/Applications/Ghost Mirror.app/Contents/MacOS/GhostMirror" ]]; then
  pass "Ghost Mirror.app"
else
  fail "Ghost Mirror.app missing — run: cd ${ROOT} && ./scripts/build.sh --release"
fi

if [[ -x "${ROOT}/.build/release/ghost-mirror-cli" ]]; then
  pass "ghost-mirror-cli"
else
  warn "CLI not built — run: cd ${ROOT} && swift build -c release"
fi

ISO="${HOME}/Library/Application Support/GhostMirror/ISOs/ubuntu-24.04.4-desktop-arm64.iso"
if [[ -f "$ISO" ]]; then
  pass "Ubuntu ISO"
else
  warn "ISO not downloaded yet"
fi

echo ""
echo "── Local mirrors ──"
if [[ -x "${ROOT}/.build/release/ghost-mirror-cli" ]]; then
  "${ROOT}/.build/release/ghost-mirror-cli" list 2>/dev/null || true
fi

echo ""
echo "============================================"
if [[ "$FAIL" -eq 0 ]]; then
  echo "  SCAN PASS"
  echo "  open ${ROOT}/Ghost\\ Mirror.app"
else
  echo "  SCAN: ${FAIL} issue(s) — fix FAIL lines above"
fi
echo "============================================"
echo ""

exit "$FAIL"
