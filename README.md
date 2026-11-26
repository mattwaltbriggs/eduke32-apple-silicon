# EDuke32 — Apple Silicon build

## What this is

Native **arm64** build of EDuke32 from the official repository
(https://voidpoint.io/terminx/eduke32), `master` HEAD `4e1f75ab9e9c2e92952a54eb45f58f3f6afd83e5`
(2026-11-25). Reported version: `r3-4e1f75ab9` (release revision pinned in
`EDUKE32_REVISION.mak`).

Built on Apple M4 / macOS 27.2 with Apple clang 21, GNU make, NASM,
SDL2 2.32.74 (Homebrew `sdl2-compat` over SDL3). OpenGL + Polymer, libvpx,
FLAC, Vorbis, XMP, mimalloc, PhysFS disabled (upstream default).

## Files

- `EDuke32.app` — self-contained game app bundle.
- `Mapster32.app` — self-contained level editor app bundle.
- `src/eduke32`, `src/mapster32` — plain command-line binaries. These link
  against Homebrew libraries at `/opt/homebrew` and require Homebrew SDL2/SDL3,
  libvpx and FLAC to be installed. The `.app` bundles include those libraries
  and do **not** need Homebrew.
- `EDuke32-arm64-r3-4e1f75ab9.zip` — distributable archive containing both app
  bundles, the plain binaries under `bin/`, `README-BUILD.md`, and
  `RELEASE-NOTES.md`.

Both `.app` bundles were smoke-tested (`-help`) and a normal launch initializes
SDL and the video subsystem successfully.

## Running

Game data is **not** included. You need Duke Nukem 3D assets (e.g. `DUKE3D.GRP`).
A copy was found at:

    /Users/matthewbriggs/Downloads/DukeNukem3D 2/c/DUKE3D/DUKE3D.GRP

Options:

1. Put `DUKE3D.GRP` (and any add-on GRP files) in the same folder as the `.app`,
   then double-click the app.
2. From a terminal, point the engine at the data directory:

       ./EDuke32.app/Contents/MacOS/eduke32 -j "/Users/matthewbriggs/Downloads/DukeNukem3D 2/c/DUKE3D"
       ./Mapster32.app/Contents/MacOS/mapster32 -j "/Users/matthewbriggs/Downloads/DukeNukem3D 2/c/DUKE3D"

3. Use the macOS startup dialog to select the game directory.

Note: `-help` / `-?` deliberately prints the usage text and exits. That is not
what happens when you launch the app normally by double-clicking it.

## Performance note (measured)

The engine was running its **Polymost** renderer (`Polymer = 0`), which uses the
fixed-function OpenGL path. On macOS this goes through Apple's deprecated
OpenGL-over-Metal translation layer and is slow.

Measured on this M4 MacBook Air, 2560x1600 fullscreen, E1L1:

- Polymost: 25–34 fps, ~23–37 ms per frame in draw
- Polymer: 120 fps (vsync cap), ~7–9 ms per frame in draw

On E1L4: Polymost 46–65 fps vs Polymer 75–87 fps.

`Polymer = 1` has been set in `~/.config/eduke32/eduke32.cfg`, so the game now
uses Polymer by default. Resolution changes and lower anisotropy did not help
Polymost materially; the renderer choice is the fix. If a particular old mod
misrenders under Polymer, switch `Polymer` back to `0` for that mod.

## Display resolution restore

When the game switches macOS to a fullscreen mode, it now restores the desktop's
originally selected display mode on the way out. Normal quit was already handled
by SDL; an extra safety net was added for forced exits:

- `source/build/src/osxbits.mm` saves the main display's `CGDisplayModeRef`
  before SDL changes modes, restores it with `atexit()` on normal exit, and
  wraps existing signal handlers (`SIGTERM`, `SIGINT`, crash signals) so a forced
  termination also restores the mode before chaining to the original handler.
- `GNUmakefile` now links `-framework CoreGraphics` on macOS.

Verified from a 3024x1964 native desktop mode: launching at 2560x1600
fullscreen and then quitting normally, or sending `SIGTERM`, both return the
display to 3024x1964. `SIGKILL` cannot be caught by any application.

## Upstream patch applied

Upstream `master` HEAD contains a broken `smmalloc` commit
("Work around GCC LTO bug with thread_local variables across TUs"): it declares
the TLS array after its use sites, redefines a local variable, and fails to
compile with Clang. To produce a working build, these files were restored from
the immediately preceding commit (they match the current `dev` branch):

- `source/build/include/smmalloc.h`
- `source/build/src/smmalloc.cpp`
- `source/build/src/smmalloc_tls.cpp`

and `smmalloc_tls.cpp` was re-added to `engine_tools_objs` in `GNUmakefile`.
Everything else is at current `master` HEAD.

## Rebuild

    cd src
    make -j8 PRETTY_OUTPUT=0 all
