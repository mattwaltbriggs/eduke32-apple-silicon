# EDuke32 r3 — Apple Silicon arm64

Native arm64 build of EDuke32 from upstream `master`
`4e1f75ab9e9c2e92952a54eb45f58f3f6afd83e5` (2026-11-25), with macOS-specific
build fixes. Reported version: `r3-4e1f75ab9`.

## Changes in r3

- Restores the originally selected macOS display resolution when leaving
  fullscreen, including on forced `SIGTERM`/`SIGINT` and crash-signal exits.
  Normal quit was already handled by SDL; this adds a CoreGraphics safety net.
- Reinstates the pre-`smmalloc` TLS commit's source files and build entry so the
  current upstream `master` compiles cleanly with Apple Clang.
- Links CoreGraphics explicitly on macOS for the display-restore helper.
- Ships self-contained `EDuke32.app` and `Mapster32.app` bundles with SDL2/SDL3,
  libvpx, FLAC and libogg included; no Homebrew install is needed for the apps.

## Asset

`EDuke32-arm64-r3-4e1f75ab9.zip` contains:

- `EDuke32.app`
- `Mapster32.app`
- `bin/eduke32` and `bin/mapster32` (plain binaries that use Homebrew libraries)
- `README-BUILD.md` and `RELEASE-NOTES.md`

Game data is **not** included. Provide your own Duke Nukem 3D assets, such as
`DUKE3D.GRP`.

## Verification

- Built cleanly with `make -j8 PRETTY_OUTPUT=0 all`, no warnings.
- Both app bundles ad-hoc codesigned and verified.
- Launched an E1L1 game at 2560x1600 fullscreen from a 3024x1964 desktop mode.
- Normal quit and forced `kill -TERM` both returned the display to 3024x1964.
- Zip integrity verified with `unzip -t`.

`SIGKILL` cannot be caught by an application, so that case cannot restore the
display mode.

## Performance note

For Apple Silicon, set `Polymer = 1` in `~/.config/eduke32/eduke32.cfg`. The
older Polymost fixed-function OpenGL path is much slower through Apple's
OpenGL-over-Metal translation layer. See `README-BUILD.md` for measurements.
