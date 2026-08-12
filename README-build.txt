Rebuilding opencode for FreeBSD from source
===========================================

Target: FreeBSD 15.1 amd64.  A clean workspace directory ~/wrk is used
throughout.  The standalone binary is ~211 MB; the .pkg (compressed)
comes out at ~49.6 MB.

This folder (opencode-fbsd/)
----------------------------
  opencode.diff            patches applied to anomalyco/opencode
  opentui-v0.4.5.diff      patches applied to anomalyco/opentui @ v0.4.5
  mkpkg.sh                 wraps the built binary into a FreeBSD .pkg

Set once before starting
------------------------
Set `SRCDIR` to the directory that contains this `README-build.txt`, both
diff files, and `mkpkg.sh`:

    SRCDIR=/tmp/opencode-build

0) Prerequisites
----------------
Run `pkg` with sudo unless you are already root.

Compatibility note (current as of Aug 2026): the FreeBSD `pkg` builds of
zig and bun are not sufficient for this native-binary build flow. Use the
upstream FreeBSD binaries from the project maintainers instead (ziglang.org
and bun GitHub releases) at the pinned versions below. When FreeBSD `pkg`
becomes compatible for this workflow, this guide will be updated.

    sudo pkg install -y git jq python3 unzip gmake

    # zig 0.15.2 - REQUIRED, PINNED. opentui's build.zig only compiles
    # with the 0.15.2 std API. The current FreeBSD pkg installs zig 0.16.0
    # (and the version gate in build.zig wrongly accepts it), but 0.16.0
    # removed std.fs.cwd(), std.mem.trimRight, b.graph.env_map, etc., so
    # `bun run build:native` dies with "struct 'fs' has no member named
    # 'cwd'" style errors. Use the official 0.15.2 build instead:
    mkdir -p ~/.local ~/.local/bin
    curl -fsSL -o zig.tar.xz \
      https://ziglang.org/download/0.15.2/zig-x86_64-freebsd-0.15.2.tar.xz
    tar -xf zig.tar.xz -C ~/.local
    export PATH="$HOME/.local/zig-x86_64-freebsd-0.15.2:$PATH"
    zig version                                   # 0.15.2

    # python3 is required: `bun install` runs a node-gyp install script
    # for tree-sitter-powershell, which needs a Python interpreter and a
    # C compiler (clang/cc ships in the FreeBSD base system).
    python3 --version                             # 3.12.x

    # bun 1.3.14 (freebsd-x64)
    # NOTE: the official installer (https://bun.sh/install) does NOT
    # support FreeBSD - it only handles darwin/linux/windows.
    #
    #   Option A (primary) - official freebsd-x64 release build; this is
    #   what the original build used (requires unzip):
    curl -fsSL -o bun.zip \
      https://github.com/oven-sh/bun/releases/download/bun-v1.3.14/bun-freebsd-x64.zip
    unzip bun.zip -d ~/.local/bun
    export PATH="$HOME/.local/bun/bun-freebsd-x64:$PATH"
    #
    #   If the GitHub download 404s, that is usually a local proxy/network
    #   issue; the URL is live and reachable from a normal network.

    bun --version                                 # 1.3.14

    # FreeBSD bun package/release can miss bunx; build:lib needs it for tsc.
    if ! command -v bunx >/dev/null 2>&1; then
      printf '#!/bin/sh\nexec bun x "$@"\n' > "$HOME/.local/bin/bunx"
      chmod +x "$HOME/.local/bin/bunx"
    fi
    export PATH="$HOME/.local/bin:$PATH"
    bunx --version || true

1) Fetch sources into ~/wrk
---------------------------
    mkdir -p ~/wrk && cd ~/wrk
    git clone https://github.com/anomalyco/opencode.git
    git clone https://github.com/anomalyco/opentui.git

    # Pin the exact revisions that were built:
    git -C opencode checkout f0afb67
    git -C opentui  checkout v0.4.5

2) Apply the patches
--------------------
    git -C ~/wrk/opentui  apply "$SRCDIR"/opentui-v0.4.5.diff
    git -C ~/wrk/opencode apply "$SRCDIR"/opencode.diff

    # Must print a freebsd target entry in allTargets:
    grep -n 'os: "freebsd"' ~/wrk/opencode/packages/opencode/script/build.ts

3) Install dependencies
-----------------------
    cd ~/wrk/opentui  && bun install
    cd ~/wrk/opencode && bun install
    # opencode bun.lock now pins koffi@2.15.6 (needed for freebsd)

    # FreeBSD-only: @ff-labs/fff-bun is published with os restrictions
    # (darwin/linux/win32), so bun skips it on freebsd. Build-time bundling
    # still imports it from @opencode-ai/core, so add a small stub package.
    mkdir -p ~/wrk/opencode/node_modules/@ff-labs/fff-bun
    printf '%s\n' '{' \
      '  "name": "@ff-labs/fff-bun",' \
      '  "version": "0.9.4-freebsd-shim",' \
      '  "type": "module",' \
      '  "main": "index.js",' \
      '  "exports": { ".": "./index.js" }' \
      '}' > ~/wrk/opencode/node_modules/@ff-labs/fff-bun/package.json
    printf '%s\n' \
      'const unavailable = () => ({ ok: false, error: "fff unavailable on freebsd" })' \
      'export const FileFinder = {' \
      '  isAvailable() { return false },' \
      '  ensureLoaded() {},' \
      '  create() { return unavailable() },' \
      '}' \
      'export default { FileFinder }' \
      > ~/wrk/opencode/node_modules/@ff-labs/fff-bun/index.js

4) Build @opentui/core (native lib + JS bundle)
-----------------------------------------------
    cd ~/wrk/opentui/packages/core
    bun run build:native
    #   zig build            -> src/zig/lib/x86_64-freebsd/libopentui.so
    #   and generates node_modules/@opentui/core-freebsd-x64/  (platform pkg)
    #   Note: first-time zig dependency fetches (uucode/yoga from GitHub)
    #   can fail transiently with "HttpConnectionClosing" on some networks.
    #   Re-running the same command often succeeds without any changes.
    bun run build:lib
    #   -> dist/  (includes the bundled koffi-*.node runtime assets)

5) Rewire the freshly built dist into opencode's bun store
----------------------------------------------------------
This is the dedup step that makes the opencode build pick up the patched
core.  The standalone binary embeds this store copy.

    STORE_CORE=$(ls -d ~/wrk/opencode/node_modules/.bun/@opentui+core@*/node_modules/@opentui/core)
    rm -rf "$STORE_CORE" && mkdir -p "$STORE_CORE"
    cp -a ~/wrk/opentui/packages/core/dist/. "$STORE_CORE"/

6) Deduplicate @opentui/core to a single module
-----------------------------------------------
If two physical copies of @opentui/core end up in the bundle,
`renderer instanceof CliRenderer` is false, a second CliRenderer is
created, and startup dies with "Cannot create CliRenderer: stdin is
already used".  Point both copies at the store one from step 5:

    # Step 6.1: point opencode's direct @opentui/core copy to STORE_CORE.
    mkdir -p ~/wrk/opencode/packages/opencode/node_modules/@opentui
    rm -rf ~/wrk/opencode/packages/opencode/node_modules/@opentui/core
    ln -s "$STORE_CORE" ~/wrk/opencode/packages/opencode/node_modules/@opentui/core

    # Step 6.2: check for the nested @opentui/core copy inside @opentui/solid.
    # Nested path pattern:
    # ~/wrk/opencode/node_modules/.bun/@opentui+solid@*/node_modules/@opentui/solid/node_modules/@opentui/core
    B=~/wrk/opencode/node_modules/.bun
    SOLID_CORE=$(ls -d $B/@opentui+solid@*/node_modules/@opentui/solid/node_modules/@opentui/core 2>/dev/null || true)

    # Step 6.3: if the nested copy exists, repoint it to STORE_CORE.
    # If it does not exist, nothing else is needed for step 6.
    if [ -n "$SOLID_CORE" ]; then
      rm -rf "$SOLID_CORE"
      ln -s "$STORE_CORE" "$SOLID_CORE"
      echo "step 6: nested core rewired: $SOLID_CORE -> $STORE_CORE"
    else
      echo "step 6: no conflicting nested @opentui/solid core copy found; dedupe already clean"
    fi

7) Make the freebsd native lib resolvable to opencode
-----------------------------------------------------
At startup the core computes `@opentui/core-freebsd-x64/libopentui.so`
(node-asset-target.ts) and imports that package:

    mkdir -p ~/wrk/opencode/node_modules/@opentui
    mkdir -p ~/wrk/opencode/packages/opencode/node_modules/@opentui
    ln -sfn ~/wrk/opentui/packages/core/node_modules/@opentui/core-freebsd-x64 \
      ~/wrk/opencode/node_modules/@opentui/core-freebsd-x64
    ln -sfn ~/wrk/opentui/packages/core/node_modules/@opentui/core-freebsd-x64 \
      ~/wrk/opencode/packages/opencode/node_modules/@opentui/core-freebsd-x64

    # Also expose koffi at opencode root (skip-install build path needs it).
    ln -sfn ~/wrk/opentui/packages/core/node_modules/koffi ~/wrk/opencode/node_modules/koffi

    # Optional quick resolver check before build:
    # Success criteria:
    #   - prints 4 lines, each starting with "OK"
    #   - no line starts with "MISS"
    #   - command exits with status 0
    bun --cwd ~/wrk/opencode/packages/opencode -e '
      const mods = [
        "@ff-labs/fff-bun",
        "koffi",
        "@opentui/core/parser.worker",
        "@opentui/core-freebsd-x64",
      ]
      let fail = false
      for (const m of mods) {
        try {
          console.log("OK  ", m, "=>", import.meta.resolve(m))
        } catch (e) {
          fail = true
          console.log("MISS", m, "=>", e?.message || String(e))
        }
      }
      if (fail) process.exit(1)
    '

8) Build the opencode binary
----------------------------
    cd ~/wrk/opencode/packages/opencode
    bun script/build.ts --single --skip-install

    # ~80 s; a quick smoke check of the output binary runs at the end.
    # Result: dist/opencode-freebsd-x64/bin/opencode  (~211 MB)

9) Sanity checks
----------------
    BIN=~/wrk/opencode/packages/opencode/dist/opencode-freebsd-x64/bin/opencode
    "$BIN" --version                                  # 0.0.0-dev-202608050033
    "$BIN" run "1+1"                                  # prints 2

    # Optional interactive launch: starts the TUI to confirm binary startup.
    # Exit with /quit (inside TUI) or Ctrl+C.
    "$BIN"

    # Optional PTY stability check (advanced):
    # FreeBSD script/pty checks can leave some terminals in a bad state.
    # Skip this unless you specifically need to test PTY startup behavior.
    #
    # If you run it, do it in a disposable shell session:
    #   PTY_LOG=/tmp/opencode-pty-smoke.log
    #   timeout -k 2 12 script -q "$PTY_LOG" "$BIN"
    #   echo $?   # 124 expected
    #   grep -n "Cannot create CliRenderer" "$PTY_LOG" || true
    #
    # If terminal state becomes corrupted, run:
    #   stty sane
    #   printf '\033[?2004l\033[?1049l\033[?1000l\033[?1002l\033[?1003l\033[?1004l\033[?1006l\033[?25h'
    #   reset

10) Package and install (as root)
---------------------------------
    BIN="$BIN" sh "$SRCDIR"/mkpkg.sh
    # writes opencode-0.0.0.20260805.pkg next to the script ($HERE/pkgout)
    sudo pkg install -y "$(ls -t "$SRCDIR"/pkgout/opencode-*.pkg | head -1)"

    # Verify the installed path-based command:
    which opencode
    opencode   # exit with /quit (inside TUI) or Ctrl+C

    mkpkg.sh is relocatable: BIN, STAGE and OUT default sensibly but can
    all be overridden via environment, e.g.
    BIN=~/wrk/opencode/packages/opencode/dist/opencode-freebsd-x64/bin/opencode \
        OUT=~/opencode-freebsd sh "$SRCDIR"/mkpkg.sh

Troubleshooting
---------------
  - "Cannot create CliRenderer: stdin is already used"
        Two physical @opentui/core copies are back in the bundle.
        Redo steps 5-6, then rebuild (step 8).
  - "TypeScript declaration generation failed: ... bunx"
        Bun on FreeBSD does not always ship bunx. Add the bunx shim in step 0.
  - "Could not resolve: @ff-labs/fff-bun"
        FreeBSD is excluded by upstream package os metadata. Recreate the
        freebsd stub package in step 3.
  - "Could not resolve: koffi"
        Ensure `~/wrk/opencode/node_modules/koffi` links to
        `~/wrk/opentui/packages/core/node_modules/koffi` (step 7).
  - "Cannot find module '@opentui/core/parser.worker'"
        The core store copy was not rewired correctly. Redo steps 5 and 6,
        then re-run step 8.
  - build prints web assets then exits without creating `dist/.../opencode`
        freebsd target is missing from opencode build script patch. Re-check
        step 2 (`grep -n 'os: "freebsd"' .../script/build.ts`).
  - "struct 'fs' has no member named 'cwd'" / "no field named 'env_map'"
        Wrong zig version. opentui's build.zig needs zig 0.15.2; pkg's
        zig 0.16.0 passes the version gate but its std removed these
        APIs and the compile fails. Reinstall 0.15.2 (step 0) and ensure
        it is first in PATH.
  - dlopen fails on a /$bunfs/ path
        The koffi load-path patch is missing from @opentui/core.
        Redo steps 4-5, then rebuild.
  - build:native fails in build.zig.zon with "HttpConnectionClosing"
        Usually a transient network/proxy/TLS fetch issue while zig downloads
        dependencies (uucode/yoga). Re-run step 4 first.
  - TUI renders nothing or segfaults
        Usually the zig/miniaudio native build; confirm zig 0.15.2 and
        rerun step 4 (bun run build:native).
