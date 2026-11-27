#!/usr/bin/env bash
# Stand-in C compiler for `cargo clippy --target x86_64-apple-darwin` on Linux.
# Some dependencies (oslog, via flutter_rust_bridge) compile C that needs the
# macOS SDK; a check never links, so an empty object file is enough.
out=""
while [ $# -gt 0 ]; do [ "$1" = "-o" ] && out="$2"; shift; done
[ -n "$out" ] && : >"$out"
exit 0
