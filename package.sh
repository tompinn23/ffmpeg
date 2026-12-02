#!/usr/bin/env bash
# Packages finished builds into the files of a GitHub release, plus SHA256SUMS over all of them.
#
#   package.sh libs   # build/dist/<platform>     -> build/release/libs/
#   package.sh cli    # build/cli/dist/<platform> -> build/release/cli/
#
# libs: ffmpeg-libs-<version>-<platform>.{tar.gz,zip}, ffmpeg-libs-<version>-headers.tar.gz,
#       ffmpeg-libs-<version>-sources.tar.gz (FFmpeg + zlib tarballs, patches, build scripts; LGPL)
# cli:  ffmpeg-cli-<version>-<platform>.{tar.gz,zip},
#       ffmpeg-cli-<version>-sources.tar.gz (every tarball the builds used, patches, build scripts; GPL)
# <version> is ffmpeg.version-build.revision from the matching properties file. Windows archives
# are zips, the rest tarballs; each has a single top-level directory named like the archive.
# Every platform must be present: a release missing one is refused. Needs GNU tar and zip.
#
# Archives are reproducible: entries sorted, owners and timestamps fixed (SOURCE_DATE_EPOCH,
# defaulting to the last commit), so re-packaging the same builds gives the same checksums.
set -euo pipefail

KIND=${1:?usage: package.sh <libs|cli>}
HERE=$(cd "$(dirname "$0")" && pwd)
BUILD=$HERE/build
DOWNLOADS=$BUILD/downloads
PLATFORMS=(linux-x86_64 windows-x86_64 macos-aarch64)
export SOURCE_DATE_EPOCH=${SOURCE_DATE_EPOCH:-$(git -C "$HERE" log -1 --format=%ct 2>/dev/null || date +%s)}

case $KIND in
    libs) PROPS=$HERE/ffmpeg.properties; DIST=$BUILD/dist; MANIFEST=natives.properties ;;
    cli)  PROPS=$HERE/cli/ffmpeg-cli.properties; DIST=$BUILD/cli/dist; MANIFEST=ffmpeg-cli.properties ;;
    *) echo "unknown kind $KIND" >&2; exit 1 ;;
esac
prop() { grep -E "^$1=" "$PROPS" | cut -d= -f2- | tr -d '\r'; }
VERSION=$(prop ffmpeg.version)-$(prop build.revision)
NAME=ffmpeg-$KIND-$VERSION
OUT=$BUILD/release/$KIND
STAGE=$BUILD/release/stage-$KIND

for p in "${PLATFORMS[@]}"; do
    [[ -f $DIST/$p/$MANIFEST ]] || { echo "!! no $KIND build for $p in $DIST - refusing to package a partial release" >&2; exit 1; }
done

rm -rf "$OUT" "$STAGE"
mkdir -p "$OUT" "$STAGE"

tarball() { # dir-under-stage archive.tar.gz
    tar -C "$STAGE" --sort=name --owner=0 --group=0 --numeric-owner --mtime="@$SOURCE_DATE_EPOCH" \
        -cf - "$1" | gzip -9n > "$2"
}
zipball() { # dir-under-stage archive.zip
    find "$STAGE/$1" -exec touch -h -d "@$SOURCE_DATE_EPOCH" {} +
    (cd "$STAGE" && find "$1" | LC_ALL=C sort | zip -qX9 "$2" -@)
}

for p in "${PLATFORMS[@]}"; do
    dir=$NAME-$p
    mkdir -p "$STAGE/$dir"
    if [[ $KIND == libs ]]; then
        (cd "$DIST/$p" && tar -cf - --exclude=./include .) | tar -xf - -C "$STAGE/$dir"
    else
        (cd "$DIST/$p" && tar -cf - --exclude=./sources.txt .) | tar -xf - -C "$STAGE/$dir"
    fi
    if [[ $p == windows-* ]]; then zipball "$dir" "$OUT/$dir.zip"; else tarball "$dir" "$OUT/$dir.tar.gz"; fi
done

if [[ $KIND == libs ]]; then
    # Identical on every platform; the bindings are written against one set.
    mkdir -p "$STAGE/$NAME-headers"
    cp -r "$DIST/${PLATFORMS[0]}/include" "$STAGE/$NAME-headers/include"
    tarball "$NAME-headers" "$OUT/$NAME-headers.tar.gz"

    SOURCES=("ffmpeg-$(prop ffmpeg.version).tar.xz" "zlib-$(prop zlib.version).tar.gz")
    SCRIPTS=(build-ffmpeg.sh build-in-docker.sh ci/install-deps.sh ci/images.properties ci/macos-env.sh ffmpeg.properties)
else
    mapfile -t SOURCES < <(cat "$DIST"/*/sources.txt | tr -d '\r' | sed '/^$/d' | sort -u)
    SCRIPTS=(cli/build-cli.sh cli/build-in-docker.sh cli/install-deps.sh cli/ffmpeg-cli.properties ci/images.properties ci/macos-env.sh)
fi

# The source offer: exactly the tarballs the binaries were built from, our patches, and the scripts.
src=$STAGE/$NAME-sources
mkdir -p "$src/sources" "$src/build"
for f in "${SOURCES[@]}"; do
    [[ -f $DOWNLOADS/$f ]] || { echo "!! source $f missing from $DOWNLOADS" >&2; exit 1; }
    cp "$DOWNLOADS/$f" "$src/sources/"
done
cp -r "$HERE/patches" "$src/patches"
for s in "${SCRIPTS[@]}"; do
    mkdir -p "$src/build/$(dirname "$s")"
    cp -r "$HERE/$s" "$src/build/$s"
done
tarball "$NAME-sources" "$OUT/$NAME-sources.tar.gz"

rm -rf "$STAGE"
(cd "$OUT" && sha256sum -- * > SHA256SUMS)
echo ">> $OUT"
cat "$OUT/SHA256SUMS"
