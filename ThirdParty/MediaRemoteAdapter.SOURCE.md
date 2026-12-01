# MediaRemoteAdapter source

The bundled `Resources/MediaRemoteMini.dylib` is a universal build of the
MediaRemoteAdapter helper used by this project.

- Upstream: https://github.com/ungive/mediaremote-adapter
- Commit: `14eed9389241d06e29f7326c19e9ebc6ec8a5f36`
- License: BSD 3-Clause, see `ThirdParty/MediaRemoteAdapter.LICENSE`
- Bundled artifact SHA-256: `2a700985c95e26096eff43de7836850f3840c5deebf2d06a1fc570ecdeb931ab`
- Local changes: the dylib itself is upstream unmodified, built only as a universal `arm64` + `x86_64` dylib. The Perl launcher in `Resources/mediaremote-mini.pl` is a minimal local rewrite of upstream's launcher, with an explicit symbol allowlist restored.
- Bundle-time note: `build.sh` re-signs the copied helper (ad-hoc), records the resulting SHA-256 values in the app's `Info.plist` (`MediaRemoteDylibSHA256`, `MediaRemoteScriptSHA256`), and the app verifies them before spawning the helper. The SHA-256 above is for the repository copy, not for the re-signed bundle copy.

The helper is loaded into the system `/usr/bin/perl` process by
`Resources/mediaremote-mini.pl`. It is not linked into the app executable.

## Rebuild

```bash
git clone https://github.com/ungive/mediaremote-adapter.git
cd mediaremote-adapter

SDK="$(xcrun --sdk macosx --show-sdk-path)"

clang -isysroot "$SDK" \
  -mmacosx-version-min=14.0 \
  -arch arm64 -arch x86_64 \
  -dynamiclib -fobjc-arc -fvisibility=default \
  -Iinclude -Isrc \
  src/adapter/*.m src/private/MediaRemote.m src/utility/*.m \
  -framework Foundation -framework AppKit -framework UniformTypeIdentifiers \
  -install_name @rpath/MediaRemoteMini.dylib -O2 \
  -o MediaRemoteMini.dylib
```

`MediaRemoteAdapter` is Copyright (c) 2025 Jonas van den Berg and is
distributed under the BSD 3-Clause License.
