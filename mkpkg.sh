#!/bin/sh
set -e

HERE=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
BIN=${BIN:-$HERE/../../opencode/packages/opencode/dist/opencode-freebsd-x64/bin/opencode}
STAGE=${STAGE:-$HERE/pkgstage}
OUT=${OUT:-$HERE/pkgout}
VERSION=0.0.0.20260805

if [ ! -x "$BIN" ]; then
  echo "binary not found: $BIN" >&2
  echo "set BIN=/path/to/opencode or run from ~/opencode-freebsd" >&2
  exit 1
fi

rm -rf "$STAGE" "$OUT"
mkdir -p "$STAGE/usr/local/bin" "$OUT"

install -m 0755 "$BIN" "$STAGE/usr/local/bin/opencode"

SIZE=$(stat -f %z "$STAGE/usr/local/bin/opencode")
SHA=$(sha256 -q "$STAGE/usr/local/bin/opencode")

cat > "$STAGE/+MANIFEST" <<EOF
name: opencode
version: ${VERSION}
origin: local/opencode
comment: AI coding agent (custom FreeBSD build)
www: https://opencode.ai
maintainer: opencode@freebsd.local
prefix: /usr/local
licenselogic: single
licenses: [MIT]
desc: OpenCode - AI coding agent for the terminal. Custom-built FreeBSD binary with native lib loading (koffi) and TUI renderer fixes.
arch: FreeBSD:15:amd64
files: {
  /usr/local/bin/opencode: "sha256:${SHA},${SIZE}"
}
message:
  OpenCode installed to /usr/local/bin/opencode.
EOF

pkg create -r "$STAGE" -m "$STAGE" -o "$OUT"

echo "=== result ==="
ls -la "$OUT"
echo "=== verify ==="
pkg info -F "$OUT/opencode-${VERSION}.pkg" 2>/dev/null | head -20 || true
