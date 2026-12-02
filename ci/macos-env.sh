# Sourced by the build scripts on macOS: the scripts use GNU userland (sha256sum, nproc, sed -i,
# sort -V, install -D) and bash 4 features, which Homebrew provides (see install-deps.sh).
# Re-executes the calling script under Homebrew's bash when the one found is macOS's 3.2.
BREW=$(brew --prefix)
for pkg in coreutils gnu-sed gnu-tar grep findutils libtool; do
    [[ -d $BREW/opt/$pkg/libexec/gnubin ]] && PATH=$BREW/opt/$pkg/libexec/gnubin:$PATH
done
export PATH=$BREW/bin:$PATH
export MACOSX_DEPLOYMENT_TARGET=13.0
# CMake 3.x from cli/install-deps.sh, ahead of Homebrew's CMake 4 (see there).
CMAKE3=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/build/cmake3/bin
[[ -x $CMAKE3/cmake ]] && export PATH=$CMAKE3:$PATH
if (( BASH_VERSINFO[0] < 4 )); then
    exec "$BREW/bin/bash" "$0" "$@"
fi
