opencode 0.0.0.20260805 for FreeBSD 15.1 (amd64)
================================================

Package:      opencode-0.0.0.20260805.pkg
Format:       FreeBSD pkg(8)
Size:         49,629,812 bytes (~49.6 MB)
ABI:          FreeBSD:15:amd64
License:      MIT
Dependencies: none - links only FreeBSD base-system libraries
  (libc, libc++, libcxxrt, libm, libthr, libexecinfo, libelf,
   libgcc_s, libsys)
Installs:     /usr/local/bin/opencode
Reports as:   0.0.0-dev-202608050033

What this is
------------
A native FreeBSD build of OpenCode, the AI coding agent for the terminal
(https://opencode.ai).  Source: github.com/anomalyco/opencode at commit
f0afb67, with its TUI renderer pinned to @opentui/core 0.4.5 patched for
FreeBSD support.

Toolchain note
--------------
Current as of Aug 2026: the FreeBSD `pkg` builds of zig and bun are not
sufficient for this native-binary build flow. Use upstream FreeBSD binaries
from the maintainers at the pinned versions in `README-build.txt`
(zig 0.15.2 from ziglang.org and bun 1.3.14 from Bun GitHub releases).
When FreeBSD `pkg` becomes compatible for this workflow, the process will
be updated.

Local-only changes versus upstream
----------------------------------
  - koffi FFI: native libraries bundled inside the standalone binary live
    under /$bunfs/, which the FreeBSD loader cannot map.  They are now
    extracted to a temp dir before dlopen (resolveKoffiLoadPath in
    @opentui/core).
  - koffi 2.15.6 added as a direct dependency of opencode.
  - @ff-labs/fff-bun: upstream package metadata excludes freebsd; the
    build flow injects a small freebsd shim so standalone bundling can
    complete on FreeBSD.
  - @opentui/core: freebsd target support in the zig build, freebsd
    entries in node-asset-target.ts / NATIVE_FILE_NAMES /
    runtime-assets.bun.ts, miniaudio build fix.
  - opencode script/build.ts: added the freebsd-x64 target.
  - TUI startup fix: the standalone build used to contain two physical
    copies of @opentui/core, so `renderer instanceof CliRenderer` was
    false and a second renderer was created, killing startup with
    "Cannot create CliRenderer: stdin is already used".  Both copies are
    deduplicated onto a single module (see README-build.txt step 6).

Install
-------
As root (or via sudo):

    pkg install -y ./opencode-0.0.0.20260805.pkg

Verify:

    opencode --version      # 0.0.0-dev-202608050033
    opencode run "1+1"      # prints 2
    opencode                # optional interactive launch; exit with /quit

Note: this is a local build carrying an unofficial version string and
the local origin local/opencode; pkg may warn about it.  The source
patches, the packaging script, and the full rebuild guide live in
this directory (start with README-build.txt).

Uninstall
---------
    pkg delete opencode
