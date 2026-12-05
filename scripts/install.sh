#!/bin/sh
# Installs the latest Sahara release.
#
#   curl -fsSL https://raw.githubusercontent.com/kanavgoyal898/Sahara/main/scripts/install.sh | sh
#
# Environment overrides:
#   SAHARA_VERSION      Version to install, e.g. 0.2.0 (default: latest release)
#   SAHARA_INSTALL_DIR  Where to put the binary (default: /usr/local/bin if
#                       writable, otherwise ~/.local/bin)
#   SAHARA_BASE_URL     Release download base URL (for mirrors and testing)

set -eu

REPO="kanavgoyal898/Sahara"
BASE_URL="${SAHARA_BASE_URL:-https://github.com/${REPO}/releases}"

say() { printf '%s\n' "$*"; }
fail() { printf 'error: %s\n' "$*" >&2; exit 1; }

[ "$(uname -s)" = "Darwin" ] || fail "Sahara only runs on macOS."
command -v curl >/dev/null 2>&1 || fail "curl is required."
command -v shasum >/dev/null 2>&1 || fail "shasum is required."

if [ -n "${SAHARA_VERSION:-}" ]; then
    version="${SAHARA_VERSION#v}"
else
    # The /latest redirect points at /tag/vX.Y.Z; read the version from it.
    latest_url="$(curl -fsSLI -o /dev/null -w '%{url_effective}' "${BASE_URL}/latest")" ||
        fail "Could not reach GitHub to find the latest release."
    version="${latest_url##*/v}"
    case "$version" in
        [0-9]*) ;;
        *) fail "No published release found. Build from source instead: see the README." ;;
    esac
fi

archive="sahara-${version}-macos-universal.tar.gz"
download="${BASE_URL}/download/v${version}"

if [ -n "${SAHARA_INSTALL_DIR:-}" ]; then
    install_dir="$SAHARA_INSTALL_DIR"
elif [ -w /usr/local/bin ]; then
    install_dir="/usr/local/bin"
else
    install_dir="${HOME}/.local/bin"
fi

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
trap 'exit 130' INT TERM

say "Downloading Sahara ${version}..."
curl -fsSL -o "${tmp}/${archive}" "${download}/${archive}" || fail "Download failed: ${download}/${archive}"
curl -fsSL -o "${tmp}/${archive}.sha256" "${download}/${archive}.sha256" || fail "Checksum download failed."

say "Verifying checksum..."
expected="$(awk '{print $1}' "${tmp}/${archive}.sha256")"
actual="$(shasum -a 256 "${tmp}/${archive}" | awk '{print $1}')"
[ -n "$expected" ] && [ "$expected" = "$actual" ] || fail "Checksum mismatch; refusing to install."

tar -xzf "${tmp}/${archive}" -C "$tmp"
[ -f "${tmp}/sahara" ] || fail "Archive did not contain the sahara binary."

mkdir -p "$install_dir"
install -m 0755 "${tmp}/sahara" "${install_dir}/sahara"
say "Installed sahara ${version} to ${install_dir}/sahara"

case ":${PATH}:" in
    *":${install_dir}:"*) say "Run 'sahara status' to get started." ;;
    *)
        say ""
        say "${install_dir} is not on your PATH. Add it with:"
        say "  echo 'export PATH=\"${install_dir}:\$PATH\"' >> ~/.zshrc && source ~/.zshrc"
        ;;
esac
