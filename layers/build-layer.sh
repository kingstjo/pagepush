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
# Build static make from source to avoid dynamic library issues (libguile, etc.)
echo "Building GNU Make 4.4.1 (static)..."
MAKE_VER="4.4.1"
curl -sfL "https://ftp.gnu.org/gnu/make/make-${MAKE_VER}.tar.gz" -o /tmp/make-src.tar.gz
tar -xzf /tmp/make-src.tar.gz -C /tmp
cd /tmp/make-${MAKE_VER}
if [ "$(uname)" = "Linux" ]; then
    ./configure --without-guile --disable-nls LDFLAGS="-static" --prefix=/tmp/make-install >/dev/null 2>&1
    make -j"$(nproc)" >/dev/null 2>&1
    cp make "$BUILD_DIR/bin/make"
else
    # Cross-compile via Docker for non-Linux (macOS dev machines)
    docker run --rm -v "$BUILD_DIR/bin:/out" -v /tmp/make-${MAKE_VER}:/src amazonlinux:2023 \
        bash -c 'dnf install -y gcc make >/dev/null 2>&1 && cd /src && ./configure --without-guile --disable-nls LDFLAGS="-static" >/dev/null 2>&1 && make -j$(nproc) >/dev/null 2>&1 && cp make /out/make'
fi
chmod +x "$BUILD_DIR/bin/make"
cd "$SCRIPT_DIR"

# s5cmd — lightweight S3 sync tool (Go static binary, no dependencies)
S5CMD_VER="2.3.0"
echo "Downloading s5cmd ${S5CMD_VER}..."
curl -sfL "https://github.com/peak/s5cmd/releases/download/v${S5CMD_VER}/s5cmd_${S5CMD_VER}_Linux-64bit.tar.gz" -o /tmp/s5cmd.tar.gz
tar -xzf /tmp/s5cmd.tar.gz -C "$BUILD_DIR/bin" s5cmd
chmod +x "$BUILD_DIR/bin/s5cmd"

# Copy full Composer directory (minus source repos, binaries, docs)
echo "Copying Composer files..."
rsync -a --exclude='.git*' \
    --exclude='pandoc/' --exclude='yq/' \
    --exclude='markdown-viewer/' \
    --exclude='README.*' --exclude='LICENSE.md' \
    --exclude='_bin/' --exclude='.sources/' \
    "$COMPOSER_DIR/" "$BUILD_DIR/composer/"

# Generate _artifacts by running a minimal build — Composer creates them on first use
echo "Generating Composer _artifacts..."
TMP_PROJECT="/tmp/composer-gen"
rm -rf "$TMP_PROJECT" && mkdir -p "$TMP_PROJECT" && cd "$TMP_PROJECT"
ln -s "$BUILD_DIR/composer" .Composer
echo 'override c_site := 1' > .composer.mk
echo '---' > index.md && echo 'pagetitle: gen' >> index.md && echo '---' >> index.md && echo '# test' >> index.md
PATH="$BUILD_DIR/bin:$PATH" make -f .Composer/Makefile install 2>&1 | tail -3
PATH="$BUILD_DIR/bin:$PATH" make 2>&1 | tail -10 || true
echo "_artifacts contents:" && ls "$BUILD_DIR/composer/_artifacts/" 2>/dev/null || echo "_artifacts not generated"
cd "$SCRIPT_DIR"

# Verify layer contents
echo ""
echo "Layer built at: $BUILD_DIR"
echo "  Pandoc: $PANDOC_VER"
echo "  YQ:     $YQ_VER"
for bin in "$BUILD_DIR/bin/"*; do
    echo "  $(basename "$bin"): $(file "$bin")"
done
ls -lh "$BUILD_DIR/bin/"
