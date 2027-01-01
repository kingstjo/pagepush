#!/bin/bash
set -euo pipefail
# Wrapper for CI — delegates to layers/Makefile
cd "$(dirname "$0")"
exec make
