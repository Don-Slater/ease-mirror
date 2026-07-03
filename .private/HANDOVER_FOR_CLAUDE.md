# Ghost Mirror — handover for Claude (final run report)

**Date:** 2026-07-02 (evening, post-commit)  
**Owner:** Mark Slater / Ease Audio  
**For:** Claude (or any agent taking over this thread)

---

## One-line pitch

**Ghost Mirror** — macOS app. Ubuntu 24.04 ARM64 in a local VM on Apple Silicon. **No accounts, no cloud, no subscription.** No pricing copy in the app UI.

---

## Final run report (give Claude this)

### Commit landed ✓

| Item | Detail |
|------|--------|
| **Repo** | `~/BenStudio/EaseMirror/` (nested git — **not** BenStudio root) |
| **Commit** | `9b4d75c` — `feat: adopt verified local ISO, 8 GB Mac light recipe, download fixes` |
| **Pushed** | **No** — local only until Mark says push |

### Headless boot test — PASS 5/5 ✓

Run on Mark's **8 GB Mac mini**, no GUI, terminal only:

```bash
bash ~/BenStudio/EaseMirror/scripts/boot-cycle-test.sh 5
```

**Result (2026-07-02 ~17:03 BST):**

```
Ghost Mirror — 5× boot cycle test
Host: 8 GB RAM
Mode: install · Mirror: 6A4FEBFD-F25A-4387-B008-967432AC460F

Preflight: ALL OK — 2.8 GB reclaimable, VM needs 2.0 GB, light recipe 2 GB / 2 CPUs

Cycle 1/5  PASS  boot-smoke OK
Cycle 2/5  PASS  boot-smoke OK
Cycle 3/5  PASS  boot-smoke OK
Cycle 4/5  PASS  boot-smoke OK
Cycle 5/5  PASS  boot-smoke OK

APP STORE BOOT TEST: PASS (5/5)
```

`boot-smoke` = headless VZ start → 2s → stop. Confirms Virtualization.framework can start/stop the VM; **does not** wait for full Ubuntu desktop.

### ISO adoption — tested ✓

| Test | Result |
|------|--------|
| Factory reset → launch | Found ISO in `GhostMirror.bak`, checksum verified, adopted in ~3s |
| Console evidence | `GhostMirror: adopted verified local ISO from .../ubuntu.iso.bak` |
| User manual download path | ISO now at `~/Library/Application Support/GhostMirror/ISOs/ubuntu-24.04.4-desktop-arm64.iso` (3.3 GB) |

### 8 GB RAM preflight — fixed ✓

| Before | After |
|--------|-------|
| Run mode asked **3.0 GB** → failed at 2.3 GB reclaimable | Compact recipe **2.0 GB** install + daily, **2 CPUs**, 1280×720 |
| Red: *"Preflight failed: need 3.0 GB for VM"* | Preflight passes at ~2.7–2.8 GB reclaimable |

**Culprits when RAM tight:** Cursor (~1.5 GB), Docker (background), IPFS, Chrome helpers. `sudo purge` helps but quitting Docker/Cursor matters more.

### Release build — compiles ✓

```bash
cd ~/BenStudio/EaseMirror && bash scripts/build.sh --release
```

Clean except pre-existing warnings in `VMStability`, `VMStore`, CLI sendable captures.

### Not yet tested ✗

1. **Full GUI install** — Install Ubuntu → Ubuntu desktop in window → Mark Installed (VM still `needs-install`)
2. **In-app 3.3 GB download** — progress bar + staging path (never run end-to-end on real download)
3. **Daily run boot** — Start after Mark Installed (headless smoke was install mode only)

---

## Current machine state (2026-07-02 evening)

| Item | Value |
|------|--------|
| VM | `6A4FEBFD-F25A-4387-B008-967432AC460F` — **Ghost Mirror**, **needs-install**, 2GB/32GB |
| ISO | Present (3.3 GB) |
| RAM | ~52% free at handover |
| Preflight | **Ready to boot** |

---

## What shipped in commit `9b4d75c`

1. **Local ISO adoption** — `LocalISOFinder.swift`: Downloads, Desktop, `GhostMirror.bak`, legacy `EaseMirror/ISOs`. Checksum-verified only via `ISOVerifier`.
2. **Download hardening** — URLSession temp staged synchronously before async verify; progress bar in UI.
3. **8 GB compact recipe** — `VMStability.swift` tiers: 2 GB / 2 CPU on ≤8 GB hosts.
4. **Help rewrite** — ubuntu.com download step, 8 GB Mac section, no pricing, repair menu docs.
5. **CLI** — tier-aware defaults; `boot-smoke` + `boot-cycle-test.sh`.

**Also in commit:** `ProductBuild.swift`, `HANDOVER_FOR_CLAUDE.md`, `DistributionInstructionsView.swift`.

---

## Still uncommitted in EaseMirror/ (separate follow-up)

Rebrand / cloud-removal WIP not in `9b4d75c`: `Package.swift`, `LinuxVMEngine.swift`, deleted cloud scripts, `CODEBASE_AUDIT.md`, etc. Do not assume these are on disk in the commit — check `git status`.

---

## Decision log

| Topic | Decision |
|-------|----------|
| Windows 11 | **REJECTED** — VZ.framework can't boot Windows ARM; no stable MS ISO URL; licensing. |
| Unverified ISO | **REJECTED** — offline = fall back to download. |
| Pricing in app | **REMOVED** |
| 8 GB daily RAM | **2 GB** (not 3 GB) |

---

## Product rules (do not regress)

- No pricing copy in app UI
- No sign-in in customer UI
- No Ghost Cloud / Vault pitch in Ghost Mirror copy
- Cloud/VPS parked — not customer funnel

---

## Commands

```bash
# Build & run
cd ~/BenStudio/EaseMirror && bash scripts/build.sh --release
open ~/BenStudio/EaseMirror/Ghost\ Mirror.app

# Preflight / headless boot (5/5 passed)
~/BenStudio/EaseMirror/Ghost\ Mirror.app/Contents/MacOS/ghost-mirror-cli diagnose
bash ~/BenStudio/EaseMirror/scripts/boot-cycle-test.sh 5

# Factory reset
pkill -x GhostMirror; rm -rf ~/Library/Application\ Support/GhostMirror
defaults delete com.easeaudio.ghostmirror 2>/dev/null

# RAM check
memory_pressure | rg "free percentage"
ps aux -m | sort -nrk 6 | head -10 | awk '{printf "%6dMB  %s\n", int($6/1024), $11}'
```

---

## Paste this to Claude to take over

```
You are taking over Ghost Mirror from Ben / Cursor (2026-07-02 evening).

Read: ~/BenStudio/EaseMirror/HANDOVER_FOR_CLAUDE.md (this file — final run report)

COMMITTED: 9b4d75c on EaseMirror/main (local, not pushed)
  feat: adopt verified local ISO, 8 GB Mac light recipe, download fixes

FINAL RUN REPORT — all passed on Mark's 8 GB Mac mini:
  • Headless boot cycle: bash scripts/boot-cycle-test.sh 5 → PASS 5/5
  • Preflight: Ready to boot · 2 GB VM recipe · ISO present
  • ISO adoption: verified local ISO from backup/Downloads — tested
  • Release build: compiles clean

NOT DONE YET:
  • GUI Install Ubuntu → desktop → Mark Installed (VM still needs-install)
  • In-app 3.3 GB download end-to-end
  • Daily run boot after Mark Installed

Current VM: 6A4FEBFD-F25A-4387-B008-967432AC460F · needs-install · 2GB/32GB

Windows 11: rejected. No pricing in app UI. Wait for Mark before push/commit more.
Wait for Mark's instruction before coding.
```

---

*Ghost Mirror — tools for producers who ship.*
