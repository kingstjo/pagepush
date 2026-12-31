#!/bin/bash
set -euo pipefail

# PagePush — Build Composer Lambda layer
# Uses Composer's make _update-all to fetch pinned x86_64 Pandoc + YQ binaries.
# See SPEC.md "Lambda Layer" for full requirements.
#
# TODO: When Composer adds arm64 Linux support, switch to arm64 downloads
#       and update infra/ to use lambda.Architecture.ARM_64

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
COMPOSER_DIR="$REPO_ROOT/.Composer"
BUILD_DIR="$SCRIPT_DIR/build"

# Clean previous build
rm -rf "$BUILD_DIR"
mkdir -p "$BUILD_DIR/bin" "$BUILD_DIR/composer"

# Read versions from Composer Makefile (single source of truth)
PANDOC_VER=$(grep '^override PANDOC_VER_COMPOSER' "$COMPOSER_DIR/Makefile" | awk '{print $NF}')
YQ_VER=$(grep '^override YQ_VER_COMPOSER' "$COMPOSER_DIR/Makefile" | awk '{print $NF}')
echo "Composer pinned versions: Pandoc=$PANDOC_VER, YQ=$YQ_VER"

# Fetch binaries via Composer's _update-all (downloads x86_64 Linux binaries)
# Requires GNU Make 4.4+, Bash 5+, GNU tools on the build machine
echo "Running make _update-all to fetch binaries..."
make -C "$COMPOSER_DIR" _update-all

# Copy binaries to layer structure
echo "Copying binaries..."
cp "$COMPOSER_DIR/_bin/pandoc-${PANDOC_VER}-linux" "$BUILD_DIR/bin/pandoc"
cp "$COMPOSER_DIR/_bin/yq-${YQ_VER}-linux"         "$BUILD_DIR/bin/yq"
chmod +x "$BUILD_DIR/bin/pandoc" "$BUILD_DIR/bin/yq"

# GNU Make — must be included (absent from provided.al2023)
# Download from Amazon Linux 2023 repo for x86_64
echo "Fetching GNU Make for x86_64..."
MAKE_RPM_URL="https://al2023-repos-us-east-1-de612dc2.s3.dualstack.us-east-1.amazonaws.com/core/mirrors/latest/x86_64/Packages/make-4.3-5.amzn2023.0.2.x86_64.rpm"
curl -sL "$MAKE_RPM_URL" -o /tmp/make.rpm
cd /tmp && rpm2cpio make.rpm | cpio -idmv ./usr/bin/make 2>/dev/null
cp /tmp/usr/bin/make "$BUILD_DIR/bin/make"
chmod +x "$BUILD_DIR/bin/make"

# Copy Composer Makefile + artifacts
echo "Copying Composer files..."
cp "$COMPOSER_DIR/Makefile" "$BUILD_DIR/composer/"
cp -r "$COMPOSER_DIR/artifacts" "$BUILD_DIR/composer/" 2>/dev/null || echo "No artifacts dir — will be extracted by make creator"

# Verify architectures
echo "Verifying binary architectures..."
for bin in "$BUILD_DIR/bin/"*; do
    ARCH=$(file "$bin")
    echo "  $(basename "$bin"): $ARCH"
    if echo "$ARCH" | grep -qv 'x86-64\|x86_64'; then
        echo "ERROR: $(basename "$bin") is not x86_64!" >&2
        exit 1
    fi
done

echo ""
echo "Layer built at: $BUILD_DIR"
echo "  Pandoc: $PANDOC_VER"
echo "  YQ:     $YQ_VER"
echo "  Make:   $(${BUILD_DIR}/bin/make --version | head -1)"
ls -lh "$BUILD_DIR/bin/"
