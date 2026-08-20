# AGENTS.md

C++ app for creating and manipulating DWG files using the Open Design
Alliance (ODA) Kernel + Drawings SDK. Containerized (Docker).

## Build

```
cmake -B build -DCMAKE_BUILD_TYPE=Release [-DODA_SDK_ROOT=/path/to/oda-sdk]
cmake --build build
```

- `dwg_automation` builds always (no ODA dependency).
- `read_dwg` only builds when `ODA_SDK_ROOT` resolves (env var or `-D` flag)
  -- see `cmake/FindODA.cmake`. Without it, CMake configures fine and just
  skips the ODA-dependent target.
- Toolchain: GCC 13 (Ubuntu 24.04 default), matching the GCC-13 dynamic ODA
  kit. Debian bookworm only ships gcc-11/gcc-12 and can't be used here --
  this is why the Dockerfile's base image is `ubuntu:24.04`, not
  `debian:bookworm-slim`.

## Docker

```
docker build -t dwg-automation .
docker run --rm dwg-automation
```

Multi-stage build (GCC 13 build stage, slim runtime stage). ODA isn't wired
into the container yet -- `read_dwg` is host-only for now (see below).

## The ODA SDK

Licensed software, never vendored into this repo. Extract your downloaded
kit somewhere (e.g. `~/oda-sdk`) and point CMake at it via `ODA_SDK_ROOT`.
`cmake/FindODA.cmake` documents the kit's actual directory layout in detail
(it differs from typical `Inc/`+`lib/` SDKs -- headers are split per module:
`Kernel/Include`, `KernelBase/Include`, `Drawing/Include`).

### License activation file

`ExSystemServices.h` (an ODA example class we compile, not something we
wrote) requires an `OdActivationInfo` file from your ODA membership portal.
Save it to `<ODA_SDK_ROOT>/ThirdParty/activation/OdActivationInfo` -- this
matches ODA's own build convention (`build/oda.cmake`'s
`add_activation_include_dirs()`), and `FindODA.cmake` picks it up
automatically from there. Never commit this file.

### Non-obvious linker gotchas (both handled in `FindODA.cmake`, don't re-break them)

- **`TD_Key` is required**, not optional. `ExHostAppServices` (ODA's example
  host-app-services class, used by any app that reads/writes files) derives
  from `OdDbHostAppServices2`, whose `key()` method is implemented in the
  static lib `lib/<abi>/libTD_Key.a` -- easy to miss since it's not in the
  `bin/<abi>/*.so` set most other libraries live in. Omitting it produces a
  vtable/typeinfo link error; **do not** "fix" that by stubbing
  `OdDbHostAppServices2::key()` yourself -- a naive `return nullptr;` stub
  links fine but segfaults deep inside ODA's own DWG header-parsing code
  (`OdDbDatabaseImpl::dwgInFields`) at runtime. This cost significant time
  to track down via gdb; the actual implementation must come from `TD_Key`.
- **`-Wl,--no-as-needed` is required** on the ODA link line. Ubuntu/Debian's
  default `--as-needed` linker behavior drops libraries like `TD_Ge.so` even
  when explicitly listed, because ODA's `.so` files depend on each other in
  ways a single left-to-right linker pass doesn't detect as "needed." Set on
  `ODA::SDK` so it applies to every ODA-linked target automatically.
- ODA's own example glue classes (`ExSystemServices`, `ExHostAppServices`,
  `ExPrintConsole`, `RxSystemServicesImpl`, `OdFileBuf`) are shipped as
  *source* under `Kernel/Extensions/ExServices/` and
  `Drawing/Extensions/ExServices/`, not prebuilt into any `.so`. They're
  compiled into the `oda_ex_services` static lib / `ODA::ExServices` target
  in `FindODA.cmake`. If a new ODA feature pulls in another undefined
  symbol, check those two `Extensions/ExServices` directories for a sibling
  `.cpp` before assuming something is missing from the SDK.
- ODA-touching targets are pinned to **C++17** (`CMakeLists.txt`), matching
  how ODA itself compiles the kit (`configure_kernel`/`configure_drawings`
  use `-std=c++17`). Don't let these targets inherit the project's C++20
  default -- header behavior/ABI can drift against the prebuilt `.so`s.

### Smoke-testing

The SDK kit ships a sample file useful for quick manual checks:
`<ODA_SDK_ROOT>/Drawing/Examples/OdWriteEx/OdWriteEx XRef.dwg` (mind the
space in the filename). ODA also ships prebuilt example binaries under
`bin/<abi>/` (e.g. `OdReadEx`) -- useful for isolating whether a bug is in
our code/build vs. the SDK/environment itself, by comparing behavior against
a known-working ODA-built binary.

## Layout

- `src/main.cpp` -- plain entry point, no ODA dependency
- `src/read_dwg.cpp` -- reads a DWG, prints original filename + version;
  first real ODA usage example in this repo
- `cmake/FindODA.cmake` -- locates the SDK, defines `ODA::SDK` and
  `ODA::ExServices` targets; read this before adding new ODA-dependent code
