#!/bin/bash
set -euo pipefail

# PagePush — Build Composer Lambda layer
#
# Follows the Composer README:
#   1. make +update-all   → fetch binaries (Pandoc, YQ) + repos
#   2. make +setup        → generate _artifacts from Makefile heredocs
#   3. Package .Composer/ + external binaries into the layer
#
# The Makefile IS Composer — all CSS, JS, templates, and config
# are heredocs inside it. +setup unpacks them into _artifacts/.

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
COMPOSER_DIR="$REPO_ROOT/.Composer"
MAKEFILE="$COMPOSER_DIR/Makefile"
BUILD_DIR="$SCRIPT_DIR/build"

# Clean previous build
rm -rf "$BUILD_DIR"
mkdir -p "$BUILD_DIR/bin" "$BUILD_DIR/composer"

########################################
# 1. Bootstrap yq (Makefile needs it at parse time)
########################################

# The Composer Makefile calls yq during evaluation to resolve YAML config.
# Without yq on PATH, +update-all silently skips work.
# Bootstrap yq first, then let Composer manage its own versions.
if ! command -v yq &>/dev/null; then
    echo "=== Bootstrapping yq ==="
    YQ_BOOTSTRAP_VER=$(grep '^override YQ_VER_COMPOSER' "$MAKEFILE" | sed 's/.*:=[[:space:]]*//')
    curl -sfL "https://github.com/mikefarah/yq/releases/download/${YQ_BOOTSTRAP_VER}/yq_linux_amd64.tar.gz" -o /tmp/yq.tar.gz
    tar -xzf /tmp/yq.tar.gz -C /tmp
    cp /tmp/yq_linux_amd64 /usr/local/bin/yq
    chmod +x /usr/local/bin/yq
    echo "  yq $YQ_BOOTSTRAP_VER"
fi

########################################
# 2. Composer setup — follow the README
########################################

echo "=== Running Composer +update-all (fetch binaries + repos) ==="
cd "$COMPOSER_DIR"
make +update-all
echo ""

echo "=== Running Composer +setup (generate _artifacts from heredocs) ==="
make +setup
cd "$SCRIPT_DIR"

########################################
# 2. Copy binaries into layer bin/
########################################

# Helper: extract 'override VAR := value' from Makefile
mk() { grep "^override $1" "$MAKEFILE" | sed 's/.*:=[[:space:]]*//' ; }

PANDOC_VER=$(mk PANDOC_VER_COMPOSER)
YQ_VER=$(mk YQ_VER_COMPOSER)

echo "=== Packaging layer binaries ==="

# Pandoc (Linux binary fetched by +update-all)
cp "$COMPOSER_DIR/pandoc/pandoc-${PANDOC_VER}-linux" "$BUILD_DIR/bin/pandoc"
chmod +x "$BUILD_DIR/bin/pandoc"
echo "  pandoc $PANDOC_VER"

# YQ (Linux binary fetched by +update-all)
cp "$COMPOSER_DIR/yq/yq-${YQ_VER}-linux" "$BUILD_DIR/bin/yq"
chmod +x "$BUILD_DIR/bin/yq"
echo "  yq $YQ_VER"

# GNU Make — same binary used above, absent from provided.al2023
cp "$(which make)" "$BUILD_DIR/bin/make"
chmod +x "$BUILD_DIR/bin/make"
echo "  make: $(make --version | head -1)"

# s5cmd — S3 sync tool
S5CMD_VER="2.3.0"
echo "  s5cmd $S5CMD_VER"
curl -sfL "https://github.com/peak/s5cmd/releases/download/v${S5CMD_VER}/s5cmd_${S5CMD_VER}_Linux-64bit.tar.gz" -o /tmp/s5cmd.tar.gz
tar -xzf /tmp/s5cmd.tar.gz -C "$BUILD_DIR/bin" s5cmd
chmod +x "$BUILD_DIR/bin/s5cmd"

########################################
# 3. Copy Composer into layer
########################################

echo "=== Packaging Composer ==="

# Include ONLY what the runtime needs — whitelist approach.
# +update-all creates many cloned repos that must not go in the layer.
# Lambda layer limit: 250 MB unzipped.
cp "$COMPOSER_DIR/Makefile" "$BUILD_DIR/composer/"
cp -r "$COMPOSER_DIR/_artifacts" "$BUILD_DIR/composer/"
cp -r "$COMPOSER_DIR/artifacts" "$BUILD_DIR/composer/"
mkdir -p "$BUILD_DIR/composer/bootstrap"
cp -r "$COMPOSER_DIR/bootstrap/dist" "$BUILD_DIR/composer/bootstrap/dist"
cp -r "$COMPOSER_DIR/revealjs" "$BUILD_DIR/composer/revealjs"
rm -rf "$BUILD_DIR/composer/revealjs/.git" "$BUILD_DIR/composer/revealjs/test" "$BUILD_DIR/composer/revealjs/examples"

echo "  composer/ $(du -sh "$BUILD_DIR/composer/" | cut -f1)"

########################################
# 4. Verify binaries and dependencies
########################################

echo ""
echo "=== Layer built at: $BUILD_DIR ==="
echo "  Pandoc: $PANDOC_VER"
echo "  YQ:     $YQ_VER"
echo "  Make:   $(make --version | head -1)"
echo ""
echo "Binaries:"
ls -lh "$BUILD_DIR/bin/"
echo ""
echo "Composer:"
du -sh "$BUILD_DIR/composer/"*/ 2>/dev/null | sort -rh
echo ""
echo "Composer _artifacts:"
find "$BUILD_DIR/composer/_artifacts" -type f 2>/dev/null | wc -l
echo " files"

# Check shared library dependencies for all binaries.
# Any libs not in the AL2023 base image must go in lib/ (mounted at /opt/lib).
echo ""
echo "=== Checking binary dependencies (ldd) ==="
mkdir -p "$BUILD_DIR/lib"
MISSING_LIBS=0
for bin in "$BUILD_DIR/bin/"*; do
    NAME=$(basename "$bin")
    echo "--- $NAME ---"
    LDD_OUTPUT=$(ldd "$bin" 2>&1) || true
    if echo "$LDD_OUTPUT" | grep -q "not a dynamic executable\|statically linked"; then
        echo "  static (no dependencies)"
    elif echo "$LDD_OUTPUT" | grep -q "not found"; then
        echo "  WARNING: missing libraries:"
        echo "$LDD_OUTPUT" | grep "not found" | sed 's/^/    /'
        MISSING_LIBS=1
    else
        echo "$LDD_OUTPUT" | sed 's/^/  /'
    fi
done

if [ "$MISSING_LIBS" -eq 1 ]; then
    echo ""
    echo "ERROR: Some binaries have missing shared libraries."
    echo "Package them into $BUILD_DIR/lib/ (Lambda mounts /opt/lib on LD_LIBRARY_PATH)."
    exit 1
fi
echo ""
echo "All binary dependencies satisfied."
