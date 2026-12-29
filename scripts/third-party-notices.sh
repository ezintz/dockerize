#!/bin/sh
# Writes the licenses of everything compiled into the binary to standard output.
# Generated for each build, because a committed copy would be outdated after every
# dependency update.
set -eu

modules=
for os in linux darwin windows; do
	found=$(GOOS=$os CGO_ENABLED=0 go list -deps \
		-f '{{with .Module}}{{if not .Main}}{{.Path}} {{.Version}} {{.Dir}}{{end}}{{end}}' .)
	modules="$modules
$found"
done

section() {
	printf '\n================================================================\n%s\n\n' "$1"
	cat "$2"
}

echo "dockerize contains the following software under its own licenses."
echo "The source of each module is available at https://proxy.golang.org or its import path."
section "Go standard library $(go env GOVERSION)" "$(go env GOROOT)/LICENSE"

echo "$modules" | sed "/^$/d" | sort -u | while read -r path version dir; do
	found=
	for file in "$dir"/LICEN[CS]E* "$dir"/COPYING* "$dir"/NOTICE*; do
		[ -f "$file" ] || continue
		case $file in */NOTICE*) ;; *) found=1 ;; esac
		section "$path $version ($(basename "$file"))" "$file"
	done
	[ -n "$found" ] || {
		echo "no license file found for $path" >&2
		exit 1
	}
done
