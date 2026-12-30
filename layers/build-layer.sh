#!/bin/bash
# PagePush — Build Composer Lambda layer
# See SPEC.md "Lambda Layer" for full requirements
#
# Must:
# 1. Read PANDOC_VER and YQ_VER from .Composer/Makefile
# 2. Download arm64 Linux binaries
# 3. Include GNU Make (absent from provided.al2023)
# 4. Copy Composer Makefile + artifacts
# 5. Verify arm64 architecture
# 6. Package as layer zip
#
# TODO: Implement per spec
