# ffmpeg

FFmpeg builds for linux-x86_64, windows-x86_64 and macos-aarch64, published as GitHub releases.

| Release tag            | What                                                                                     | Pins                       |
|------------------------|------------------------------------------------------------------------------------------|----------------------------|
| `libs-<ver>-<rev>`     | LGPL shared avutil, avcodec, avformat (probe-only: demuxers/decoders, no encoders) | `ffmpeg.properties`        |
| `cli-<ver>-<rev>`      | Static GPL `ffmpeg` executable for transcoding, with hardware encoders                   | `cli/ffmpeg-cli.properties` |

## Release assets

```
ffmpeg-libs-9.0.2-4-linux-x86_64.tar.gz     ffmpeg-cli-9.0.2-3-linux-x86_64.tar.gz
ffmpeg-libs-9.0.2-4-windows-x86_64.zip      ffmpeg-cli-9.0.2-3-windows-x86_64.zip
ffmpeg-libs-9.0.2-4-macos-aarch64.tar.gz    ffmpeg-cli-9.0.2-3-macos-aarch64.tar.gz
ffmpeg-libs-9.0.2-4-headers.tar.gz          ffmpeg-cli-9.0.2-3-sources.tar.gz
ffmpeg-libs-9.0.2-4-sources.tar.gz          SHA256SUMS
SHA256SUMS
```

Each archive has one top-level directory named like the archive. Inside, `natives.properties` (libs)
or `ffmpeg-cli.properties` (cli) records the version, configure line, patches and the sha256 of every
binary; `natives.properties` also gives `libs=` in the order they must be loaded.

## Verifying

```sh
sha256sum -c SHA256SUMS --ignore-missing
gh attestation verify ffmpeg-cli-9.0.2-3-linux-x86_64.tar.gz --repo <owner>/ffmpeg   # built by this repo's CI
```

Consumers should pin the sha256 of the archive they download rather than trust `SHA256SUMS` fetched
alongside it.

## Building

```sh
bash build-in-docker.sh <platform>       # libs -> build/dist/<platform>
bash cli/build-in-docker.sh <platform>   # cli  -> build/cli/dist/<platform>
bash package.sh libs|cli                 # -> build/release/<kind>/ (needs all three platforms)
```

Linux builds in AlmaLinux 8 (glibc 2.28+), Windows cross-compiles with mingw-w64 on Debian, macOS
builds natively on Apple silicon (see `ci/`).

## Releasing

Bump `build.revision` (or the FFmpeg version and sha256) in the relevant properties file, push,
then run the `libs` or `cli` workflow manually with **release** ticked. A tag that already exists
is refused.
