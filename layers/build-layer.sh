#!/bin/bash
set -euo pipefail

# PagePush — Build Composer Lambda layer
# All versions, URLs, and filenames are extracted from the Composer Makefile.
# See SPEC.md "Lambda Layer" for full requirements.
#
# Makefile variables used:
#   PANDOC_VER_COMPOSER, PANDOC_BIN_NAME, PANDOC_URL, PANDOC_LNX_SRC
#   YQ_VER_COMPOSER, YQ_BIN_NAME, YQ_URL, YQ_LNX_SRC

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
COMPOSER_DIR="$REPO_ROOT/.Composer"
MAKEFILE="$COMPOSER_DIR/Makefile"
BUILD_DIR="$SCRIPT_DIR/build"

# Clean previous build
rm -rf "$BUILD_DIR"
mkdir -p "$BUILD_DIR/bin" "$BUILD_DIR/composer"

# Helper: extract 'override VAR := value' from Makefile
mk() { grep "^override $1" "$MAKEFILE" | sed 's/.*:=[[:space:]]*//' ; }

# Helper: resolve Make variable references — $(VAR) → $VAR value
resolve() {
    local val="$1"
    val="${val/'$(PANDOC_VER)'/$PANDOC_VER}"
    val="${val/'$(PANDOC_BIN_NAME)'/$PANDOC_BIN_NAME}"
    val="${val/'$(YQ_VER)'/$YQ_VER}"
    val="${val/'$(YQ_BIN_NAME)'/$YQ_BIN_NAME}"
    echo "$val"
}

# Read all base values first (resolve() references all of them)
PANDOC_VER=$(mk PANDOC_VER_COMPOSER)
PANDOC_BIN_NAME=$(mk PANDOC_BIN_NAME)
YQ_VER=$(mk YQ_VER_COMPOSER)
YQ_BIN_NAME=$(mk YQ_BIN_NAME)

# Resolve URLs and filenames (depends on base values above)
PANDOC_URL=$(resolve "$(mk 'PANDOC_URL\b')")
PANDOC_LNX_SRC=$(resolve "$(mk PANDOC_LNX_SRC)")
YQ_URL=$(resolve "$(mk 'YQ_URL\b')")
YQ_LNX_SRC=$(resolve "$(mk YQ_LNX_SRC)")

echo "Composer Makefile values:"
echo "  Pandoc $PANDOC_VER: $PANDOC_URL/$PANDOC_LNX_SRC"
echo "  YQ     $YQ_VER: $YQ_URL/$YQ_LNX_SRC"

# Download Pandoc x86_64 Linux binary
echo "Downloading Pandoc ${PANDOC_VER}..."
curl -sfL "$PANDOC_URL/$PANDOC_LNX_SRC" -o /tmp/pandoc.tar.gz
tar -xzf /tmp/pandoc.tar.gz -C /tmp
cp "/tmp/${PANDOC_BIN_NAME}-${PANDOC_VER}/bin/${PANDOC_BIN_NAME}" "$BUILD_DIR/bin/pandoc"
chmod +x "$BUILD_DIR/bin/pandoc"

# Download YQ x86_64 Linux binary
echo "Downloading YQ ${YQ_VER}..."
curl -sfL "$YQ_URL/$YQ_LNX_SRC" -o /tmp/yq.tar.gz
tar -xzf /tmp/yq.tar.gz -C /tmp
cp "/tmp/${YQ_BIN_NAME}_linux_amd64" "$BUILD_DIR/bin/yq"
chmod +x "$BUILD_DIR/bin/yq"

# GNU Make — must be included (absent from provided.al2023)
# Extract from AL2023 Docker image (repos require signed requests)
echo "Fetching GNU Make for x86_64 from AL2023..."
if command -v docker &>/dev/null; then
    docker run --rm -v "$BUILD_DIR/bin:/out" amazonlinux:2023 \
        bash -c 'dnf install -y make >/dev/null 2>&1 && cp /usr/bin/make /out/make && chmod +x /out/make'
else
    # Fallback: use system make if already x86_64 Linux (e.g. GitHub runner)
    cp "$(command -v make)" "$BUILD_DIR/bin/make"
    chmod +x "$BUILD_DIR/bin/make"
fi

# s5cmd — lightweight S3 sync tool (Go static binary, no dependencies)
S5CMD_VER="2.3.0"
echo "Downloading s5cmd ${S5CMD_VER}..."
curl -sfL "https://github.com/peak/s5cmd/releases/download/v${S5CMD_VER}/s5cmd_${S5CMD_VER}_Linux-64bit.tar.gz" -o /tmp/s5cmd.tar.gz
tar -xzf /tmp/s5cmd.tar.gz -C "$BUILD_DIR/bin" s5cmd
chmod +x "$BUILD_DIR/bin/s5cmd"

# Copy Composer Makefile + artifacts
echo "Copying Composer files..."
cp "$MAKEFILE" "$BUILD_DIR/composer/"
cp -r "$COMPOSER_DIR/artifacts" "$BUILD_DIR/composer/" 2>/dev/null || echo "No artifacts dir"

# Verify layer contents
echo ""
echo "Layer built at: $BUILD_DIR"
echo "  Pandoc: $PANDOC_VER"
echo "  YQ:     $YQ_VER"
for bin in "$BUILD_DIR/bin/"*; do
    echo "  $(basename "$bin"): $(file "$bin")"
done
ls -lh "$BUILD_DIR/bin/"
