#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT
swiftc -frontend -parse Dot/*.swift
swiftc -warnings-as-errors Dot/DotState.swift Tests/main.swift -o "$scratch/dot-tests"
"$scratch/dot-tests"
