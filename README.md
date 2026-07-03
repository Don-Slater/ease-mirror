# Ghost Mirror

A small SwiftUI Mac app for running Ubuntu virtual machines on Apple Silicon.
Uses Apple's Virtualization.framework directly. No wrappers, no QEMU, no
extra runtimes. Just a lightweight UI over what macOS already ships.

**Status:** early alpha. Source-only. Built for people comfortable cloning
a repo and running a build script. If you want a signed download, come back
later.

---

## What it does

- Boots Ubuntu 24.04 ARM64 as a virtual machine on Apple Silicon Macs
- Downloads the ISO from cdimage.ubuntu.com and verifies the SHA-256
- Manages VM disk images and configuration
- Simple, focused UI — one VM, running

## What it doesn't do (yet)

- Not signed. You build it yourself.
- Not sandboxed for App Store distribution.
- No multi-VM management yet.
- No shared folders between host and guest.
- No snapshots.

## What it isn't

Not a UTM replacement. UTM is free, mature, supports many more architectures,
and does more things. Ghost Mirror is smaller, focused on one workflow
(Ubuntu on Apple Silicon), and shipped for people who prefer minimal apps.
Use whichever fits.

---

## Requirements

- macOS 13 Ventura or later
- Apple Silicon (M1/M2/M3/M4 — Intel Macs not supported by Virtualization.framework's Linux path)
- Xcode Command Line Tools installed (`xcode-select --install`)
- ~10 GB free disk space for Ubuntu ISO + VM disk

## Build & run

```bash
git clone https://github.com/markslater/ghost-mirror
cd ghost-mirror
scripts/build.sh --release
open build/GhostMirror.app
```

First launch will offer to download the Ubuntu ISO (~6 GB, one time).

## Known issues

- URLSession temp-file race in the ISO download path can cause verification failures on flaky connections. Retry usually works.
- ISO download progress isn't currently rendered in the UI — it's downloading, you just can't see it.
- Occasional slow first-boot on 8 GB Macs. 16 GB recommended.

## License

MIT. See [LICENSE](LICENSE).

## Support the project

If Ghost Mirror is useful to you and you'd like to buy me a coffee, there's
a Sponsor button on this repo. Ko-fi and GitHub Sponsors both work. No
pressure — the app is and will remain free.

## Author

Built by Mark Slater at [Ease Audio](https://easeaudio.com). Ghost Mirror is
part of a small suite of Mac tools for producers and developers who like
minimal apps.
