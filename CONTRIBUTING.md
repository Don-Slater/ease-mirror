# Contributing to Ghost Mirror

Ghost Mirror is a small, focused app. Contributions are welcome but the scope
is deliberately narrow — Ubuntu on Apple Silicon, one VM at a time, minimal
UI.

## Before opening a PR

1. Open an issue first if the change is more than ~50 lines. Saves everyone
   time if the direction isn't right.
2. Build from a clean clone before submitting: `scripts/build.sh --release`.
3. Don't add new dependencies unless there's a strong reason.

## Style

- Swift standard formatting (Xcode default).
- SwiftUI idioms preferred over AppKit where practical.
- Comments explain *why*, not *what*.

## Scope

**Yes:** bug fixes, UI polish, error messaging, macOS 15+ compatibility,
performance on smaller Macs.

**No:** multi-architecture support (QEMU integration), Windows guest
support, cloud sync features. If you want these, UTM does them well.

## Reporting bugs

Include:
- macOS version
- Mac model + RAM
- What you did, what happened, what you expected
- Console output if the app crashed

## License

By contributing, you agree your work is MIT licensed under the same terms as
the project.
