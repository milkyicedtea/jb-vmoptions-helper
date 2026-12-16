#!/usr/bin/env bash
set -euo pipefail

usage() {
    echo "Usage: $0 <version|major|minor|patch>" >&2
    exit 1
}

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
manifest="$root/Cargo.toml"
lockfile="$root/Cargo.lock"
pkgbuild="$root/packaging/aur/PKGBUILD"

current="$(sed -nE 's/^version = "([^"]+)"/\1/p' "$manifest" | head -n1)"
if [[ -z "$current" ]]; then
    echo "error: could not read package version from $manifest" >&2
    exit 1
fi

arg="${1:-}"
if [[ -z "$arg" ]]; then
    usage
fi

next="$arg"
case "$arg" in
    major|minor|patch)
        IFS=. read -r major minor patch <<< "$current"
        case "$arg" in
            major) major=$((major + 1)); minor=0; patch=0 ;;
            minor) minor=$((minor + 1)); patch=0 ;;
            patch) patch=$((patch + 1)) ;;
        esac
        next="$major.$minor.$patch"
        ;;
    *)
        next="${next#v}"
        ;;
esac

if [[ ! "$next" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
    usage
fi

sed -i -E "0,/^version = \"[^\"]+\"/s//version = \"$next\"/" "$manifest"

tmp="$(mktemp)"
trap 'rm -f "$tmp"' EXIT
if ! awk -v pkg="jb-vmoptions-helper" -v ver="$next" '
    $0 == "name = \"" pkg "\"" { in_pkg = 1; print; next }
    in_pkg && $0 ~ /^version = "/ {
        print "version = \"" ver "\""
        in_pkg = 0
        done = 1
        next
    }
    { print }
    END { if (!done) exit 1 }
' "$lockfile" > "$tmp"; then
    echo "error: package jb-vmoptions-helper not found in $lockfile" >&2
    exit 1
fi
mv "$tmp" "$lockfile"
trap - EXIT

sed -i -E "s/^pkgver=.*/pkgver=$next/; s/^pkgrel=.*/pkgrel=1/" "$pkgbuild"

echo "$current -> $next"
