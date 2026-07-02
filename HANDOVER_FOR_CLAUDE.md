# Ghost Mirror — handover for Claude (from Ben / Cursor session)

**Date:** 2026-07-02 (evening)  
**Owner:** Mark Slater / Ease Audio  
**For:** Claude (or any agent taking over this thread)

---

## One-line pitch

**Ghost Mirror** — macOS app. Ubuntu 24.04 ARM64 in a local VM on Apple Silicon. **No accounts, no cloud, no subscription.** No pricing copy in the app UI (price set in App Store Connect when ready).

---

## What we are building

| Item | Detail |
|------|--------|
| Product | Native Mac app (Swift / SwiftUI + Virtualization.framework) |
| Target | Apple Silicon only, macOS 13+ |
| Guest OS | Ubuntu 24.04 desktop ARM64 ISO |
| Customer flow | Install Ubuntu → Mark Installed → Stop → Start daily use |
| Repo path | `~/BenStudio/EaseMirror/` |
| Mark's Mac | **8 GB RAM** Mac mini — primary test machine |

---

## What changed in THIS session — all uncommitted

### 1. First-run local ISO adoption (tested ✓)
- **`LocalISOFinder.swift` (new)** — searches Downloads, Desktop, `GhostMirror.bak`, legacy `EaseMirror/ISOs`. Strict `ubuntu-*-desktop-arm64.iso` names; renamed backups only inside `.bak`. **Checksum-verified only** via `ISOVerifier.verify(fileURL:against:)`. Copies (never moves) to `VMPaths.defaultUbuntuISO`.
- **`ISOVerifier.swift`** — `expectedHash(for:)` / `verify(fileURL:against:)` for per-filename SHA256SUMS lookup.
- **`AppModel.swift`** — `adoptLocalISOIfAvailable()` at launch + before download in `startUbuntu()`. Status: `"Found existing Ubuntu ISO — verified"`.

### 2. Download path fixes
- **`GhostCloudBridge.swift`** — URLSession temp moved synchronously to `.staging` before async verify (fixes race).
- **`ContentView.swift`** — download progress bar + `%` when `isoDownloading`.

### 3. Help sheet (`DistributionInstructionsView.swift`)
- All **£20 pricing removed** from UI.
- First run leads with download from [ubuntu.com/download/desktop](https://ubuntu.com/download/desktop) (clickable markdown).
- **"8 GB Mac"** section: light VM recipe + quit heavy apps tip.
- **"If something goes wrong"** — Repair EFI / Reset & Install Ubuntu.

### 4. 8 GB Mac memory recipe (critical — fixes preflight failures)
- **`VMStability.swift`** — `HostMemoryTier`: compact (≤8 GB), standard (≤16), comfortable.
- **Compact recipe:** install **2 GB** / 2 CPU / 1280×720; daily run **2 GB** / 2 CPU / 1280×720.
- `recommendedMemoryGB()` → 2 on compact (was briefly 3 — caused *"need 3.0 GB for VM"* preflight fail when only 2.3 GB reclaimable).
- `effectiveRunMemoryGB` / `effectiveRunCPUCount` tier caps. Memory balloon unchanged.
- Preflight Host RAM message shows recipe on compact Macs.
- **`AppModel.swift`**, **`EaseMirrorCLI/main.swift`**, **`ContentView.swift`** — defaults/stepper use tier-aware RAM/CPU.

### 5. Headless boot testing (tested ✓)
- **`ghost-mirror-cli boot-smoke [uuid]`** — headless start, 2s, stop (no GUI).
- **`scripts/boot-cycle-test.sh 5`** — 5× smoke on 8 GB Mac: **PASS 5/5** (2026-07-02 ~17:03).

---

## Mark's Mac — current state (2026-07-02 evening)

| Item | State |
|------|--------|
| VM | `6A4FEBFD-F25A-4387-B008-967432AC460F` — **Ghost Mirror**, **needs-install**, 2GB/32GB |
| ISO | Present: `~/Library/Application Support/GhostMirror/ISOs/ubuntu-24.04.4-desktop-arm64.iso` (3.3 GB) |
| App data | Factory-reset earlier today; layout recreated. Backups (`GhostMirror.bak`, etc.) still on disk but ISOs were wiped at one point — live ISO restored. |
| RAM | ~69% free at handover (was 5% when preflight failed — Docker/Cursor were the culprits) |
| Git | `EaseMirror/` still **untracked** in BenStudio repo — **no commits** |

---

## Test evidence

```
# ISO adoption (earlier)
GhostMirror: adopted verified local ISO from .../GhostMirror.bak/ISOs/ubuntu.iso.bak

# Boot cycle (headless, no GUI)
bash ~/BenStudio/EaseMirror/scripts/boot-cycle-test.sh 5
→ APP STORE BOOT TEST: PASS (5/5)

# Preflight (current)
→ Ready to boot · 2.8 GB reclaimable · VM needs 2.0 GB · light recipe 2 GB / 2 CPUs
```

**Not yet tested:** full Ubuntu desktop appearing in GUI after Install; end-to-end in-app 3.3 GB download with progress bar.

---

## Pending commit (awaiting Mark's sign-off — do NOT auto-commit)

Stage exactly:
```
EaseMirror/Sources/EaseMirrorCore/Support/LocalISOFinder.swift
EaseMirror/Sources/EaseMirrorCore/Support/ISOVerifier.swift
EaseMirror/Sources/EaseMirrorCore/Ghost/GhostCloudBridge.swift
EaseMirror/Sources/EaseMirrorCore/Engine/VMStability.swift
EaseMirror/Sources/EaseMirror/ViewModels/AppModel.swift
EaseMirror/Sources/EaseMirror/Views/ContentView.swift
EaseMirror/Sources/EaseMirror/Views/DistributionInstructionsView.swift
EaseMirror/Sources/EaseMirrorCLI/main.swift
```

Message:
```
feat: adopt verified local ISO, 8 GB Mac light recipe, download fixes

Search Mac for existing Ubuntu ISO before downloading; checksum-verify only.
Compact-host recipe (2 GB / 2 CPU) fixes preflight on 8 GB Macs. Staged download
temp file, progress UI, Help updates, no pricing copy in app.
```

---

## Decision log

| Topic | Decision |
|-------|----------|
| Windows 11 button | **REJECTED** — VZ.framework can't boot Windows ARM; no stable Microsoft ISO URL; licensing. Separate product if ever needed. |
| Unverified ISO adoption | **REJECTED** — offline = fall back to download. |
| Pricing in app UI | **REMOVED** — App Store Connect sets price later. |
| 8 GB daily RAM | **2 GB** (not 3 GB) — only realistic budget with macOS + Cursor/Docker running. |

---

## Product rules (do not regress)

- No pricing copy in app UI
- No email / Google / Apple sign-in in customer UI
- No Ghost Cloud / Vault / 2 TB cloud pitch in Ghost Mirror copy
- Cloud/VPS code parked — not customer funnel

---

## Known gaps / next work

1. **GUI install boot** — click Install Ubuntu, wait for desktop, Mark Installed (VM still `needs-install`)
2. **In-app download test** — progress bar + staging path on real 3.3 GB pull
3. **After-download UX** — no auto-start after download completes (user clicks again)
4. **App Store** — sandbox off, no StoreKit, ad-hoc sign (`CODEBASE_AUDIT.md`)
5. **Git** — first commit when Mark approves

---

## Key paths & commands

```
~/BenStudio/EaseMirror/Ghost Mirror.app
~/Library/Application Support/GhostMirror/
~/BenStudio/EaseMirror/HANDOVER_FOR_CLAUDE.md   ← this file
~/BenStudio/EaseMirror/CODEBASE_AUDIT.md
~/BenStudio/RESUME_HERE.md                      ← may be stale on RAM defaults
```

```bash
# Build & run
cd ~/BenStudio/EaseMirror && bash scripts/build.sh --release
open ~/BenStudio/EaseMirror/Ghost\ Mirror.app

# Preflight / headless boot
~/BenStudio/EaseMirror/Ghost\ Mirror.app/Contents/MacOS/ghost-mirror-cli diagnose
~/BenStudio/EaseMirror/Ghost\ Mirror.app/Contents/MacOS/ghost-mirror-cli boot-smoke
bash ~/BenStudio/EaseMirror/scripts/boot-cycle-test.sh 5

# Factory reset (Mark has run this — wipes live app data only)
pkill -x GhostMirror; rm -rf ~/Library/Application\ Support/GhostMirror
defaults delete com.easeaudio.ghostmirror 2>/dev/null

# RAM check
memory_pressure | rg "free percentage"
ps aux -m | sort -nrk 6 | head -10 | awk '{printf "%6dMB  %s\n", int($6/1024), $11}'
```

---

## Paste this to Claude to take over

```
You are taking over Ghost Mirror from a Ben / Cursor session (2026-07-02 evening).

Read in order:
1. ~/BenStudio/EaseMirror/HANDOVER_FOR_CLAUDE.md
2. ~/BenStudio/EaseMirror/CODEBASE_AUDIT.md
3. ~/BenStudio/RESUME_HERE.md (note: RAM section may predate compact 2 GB recipe)

Product: local Ubuntu VM on Apple Silicon. 8 GB Mac mini is the test machine.
No sign-in. No cloud. No pricing in app UI.

Shipped (uncommitted): local ISO search + verify, download race fix, progress UI,
Help rewrite, 8 GB compact recipe (2 GB / 2 CPU — fixes preflight "need 3.0 GB").
Headless boot-smoke: 5/5 PASS via boot-cycle-test.sh.

Current VM: 6A4FEBFD-F25A-4387-B008-967432AC460F — needs-install, 2GB/32GB, ISO present.
Next likely task: GUI Install Ubuntu → desktop → Mark Installed.

Windows 11: rejected. Do not implement without separate architecture plan.
Wait for Mark's explicit sign-off before git commit.
Wait for Mark's instruction before coding.
```

---

*Ghost Mirror — tools for producers who ship.*
