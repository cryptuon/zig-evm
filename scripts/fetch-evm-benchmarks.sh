#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
rev=d8b88f4046a87d6b902378cef752591f95427b43
dest=benchmarks/evm-benchmarks
if [ -f "$dest/.revision" ] && [ "$(cat "$dest/.revision")" = "$rev" ]; then
    exit 0
fi
mkdir -p benchmarks
tmp=$(mktemp -d benchmarks/.fetch-XXXXXX)
trap 'rm -rf "$tmp"' EXIT
curl -fsSL "https://codeload.github.com/ipsilon/evm-benchmarks/tar.gz/$rev" -o "$tmp/archive.tar.gz"
tar -xzf "$tmp/archive.tar.gz" -C "$tmp"
echo "$rev" > "$tmp/evm-benchmarks-$rev/.revision"
if [ -e "$dest" ]; then
    echo "Move existing $dest aside before fetching $rev" >&2
    exit 1
fi
mv "$tmp/evm-benchmarks-$rev" "$dest"
