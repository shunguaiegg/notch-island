# MediaRemoteAdapter source

The bundled `Resources/MediaRemoteMini.dylib` is a universal build of the
MediaRemoteAdapter helper used by this project.

- Upstream: https://github.com/ungive/mediaremote-adapter
- Commit: `14eed9389241d06e29f7326c19e9ebc6ec8a5f36`
- License: BSD 3-Clause, see `ThirdParty/MediaRemoteAdapter.LICENSE`
- Bundled artifact SHA-256: `04b90a067d1af26166f47aae41a649748bd66f1a0f6a96e8e498c0891271c1ac`
- Local changes: the dylib is built from upstream source at the pinned commit with one change: `src/adapter/test.m` (the test harness, which can launch an arbitrary executable via `NSTask`) is excluded from the build. It is compiled as a universal `arm64` + `x86_64` dylib. The Perl launcher in `Resources/mediaremote-mini.pl` is a minimal local rewrite of upstream's launcher, with an explicit symbol allowlist restored.
- Residual string note: `com.vandenbe.MediaRemoteAdapter.TestClient` still appears in `src/adapter/get.m` as a defensive check that ignores responses from a test client; it cannot launch processes.
- Bundle-time note: `build.sh` re-signs the copied helper (ad-hoc), records the resulting SHA-256 values in the app's `Info.plist` (`MediaRemoteDylibSHA256`, `MediaRemoteScriptSHA256`), and the app verifies them before spawning the helper. The SHA-256 above is for the repository copy, not for the re-signed bundle copy.

The helper is loaded into the system `/usr/bin/perl` process by
`Resources/mediaremote-mini.pl`. It is not linked into the app executable.

## Rebuild

```bash
git clone https://github.com/ungive/mediaremote-adapter.git
cd mediaremote-adapter
git checkout 14eed9389241d06e29f7326c19e9ebc6ec8a5f36

SDK="$(xcrun --sdk macosx --show-sdk-path)"

# src/adapter/test.m is intentionally omitted (test harness with NSTask).
clang -isysroot "$SDK" \
  -mmacosx-version-min=14.0 \
  -arch arm64 -arch x86_64 \
  -dynamiclib -fobjc-arc -fvisibility=default \
  -Iinclude -Isrc \
  src/adapter/env.m src/adapter/get.m src/adapter/globals.m src/adapter/keys.m \
  src/adapter/now_playing.m src/adapter/repeat.m src/adapter/seek.m \
  src/adapter/send.m src/adapter/shuffle.m src/adapter/speed.m src/adapter/stream.m \
  src/private/MediaRemote.m src/utility/*.m \
  -framework Foundation -framework AppKit -framework UniformTypeIdentifiers \
  -install_name @rpath/MediaRemoteMini.dylib -O2 \
  -o MediaRemoteMini.dylib
```

`MediaRemoteAdapter` is Copyright (c) 2025 Jonas van den Berg and is
distributed under the BSD 3-Clause License.
