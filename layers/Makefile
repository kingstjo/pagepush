# PagePush — Lambda Layer Build
#
# Steps:
#   1. Bootstrap yq  → needed for Composer Makefile parse
#   2. +update-src    → clone repos (bootstrap, font-awesome, etc.)
#   3. Download Linux binaries (Pandoc, YQ) directly via curl
#      (skips +update-bin which needs 7z for Windows/macOS zips)
#   4. +setup         → generate _artifacts from Makefile heredocs
#   5. Package .Composer/ + external binaries into the layer
#   6. ldd verify     → check binary dependencies against AL2023
#
# Usage:
#   cd layers && make          # build everything
#   cd layers && make clean    # remove build artifacts
#   cd layers && make verify   # just check ldd deps

COMPOSER_DIR := $(abspath ../.Composer)
COMPOSER_MK  := $(COMPOSER_DIR)/Makefile
BUILD_DIR    := $(CURDIR)/build

# Read versions from Composer Makefile
mk = $(shell grep '^override $(1)' $(COMPOSER_MK) | sed 's/.*:=[[:space:]]*//')
PANDOC_VER := $(call mk,PANDOC_VER_COMPOSER)
YQ_VER     := $(call mk,YQ_VER_COMPOSER)
S5CMD_VER  := 2.3.0
MAKE_VER   := 4.4.1

# Detect architecture for downloads
ARCH := $(shell uname -m)
ifeq ($(ARCH),arm64)
    YQ_ARCH := arm64
else
    YQ_ARCH := amd64
endif

.PHONY: all clean bootstrap composer binaries layer verify

all: layer verify
	@echo ""
	@echo "=== Layer complete: $(BUILD_DIR) ==="
	@du -sh $(BUILD_DIR)

########################################
# 1. Bootstrap yq (Makefile needs it at parse time)
########################################

# The Composer Makefile calls yq during evaluation to resolve YAML config.
# Without yq on PATH, +update-all silently skips work.
bootstrap:
	@if ! command -v yq >/dev/null 2>&1; then \
		echo "=== Bootstrapping yq $(YQ_VER) ==="; \
		curl -sfL "https://github.com/mikefarah/yq/releases/download/v$(YQ_VER)/yq_$(shell uname -s | tr A-Z a-z)_$(YQ_ARCH).tar.gz" -o /tmp/yq.tar.gz; \
		tar -xzf /tmp/yq.tar.gz -C /tmp; \
		cp /tmp/yq_$(shell uname -s | tr A-Z a-z)_$(YQ_ARCH) /usr/local/bin/yq; \
		chmod +x /usr/local/bin/yq; \
	else \
		echo "=== yq already available: $$(yq --version) ==="; \
	fi

########################################
# 2. Composer setup — follow the README
########################################

composer: bootstrap
	@echo "=== Running Composer +update-src (clone repos) ==="
	cd $(COMPOSER_DIR) && $(MAKE) +update-src
	@echo ""
	@echo "=== Downloading Pandoc $(PANDOC_VER) (Linux) ==="
	mkdir -p $(COMPOSER_DIR)/pandoc $(COMPOSER_DIR)/yq
	curl -sfL "https://github.com/jgm/pandoc/releases/download/$(PANDOC_VER)/pandoc-$(PANDOC_VER)-linux-amd64.tar.gz" -o /tmp/pandoc.tar.gz
	tar -xzf /tmp/pandoc.tar.gz -C /tmp
	cp /tmp/pandoc-$(PANDOC_VER)/bin/pandoc $(COMPOSER_DIR)/pandoc/pandoc-$(PANDOC_VER)-linux
	chmod +x $(COMPOSER_DIR)/pandoc/pandoc-$(PANDOC_VER)-linux
	@echo "=== Downloading YQ $(YQ_VER) (Linux) ==="
	curl -sfL "https://github.com/mikefarah/yq/releases/download/v$(YQ_VER)/yq_linux_amd64.tar.gz" -o /tmp/yq.tar.gz
	tar -xzf /tmp/yq.tar.gz -C /tmp
	cp /tmp/yq_linux_amd64 $(COMPOSER_DIR)/yq/yq-$(YQ_VER)-linux
	chmod +x $(COMPOSER_DIR)/yq/yq-$(YQ_VER)-linux
	@echo ""
	@echo "=== Running Composer +setup (generate _artifacts from heredocs) ==="
	cd $(COMPOSER_DIR) && $(MAKE) +setup

########################################
# 3. Package binaries and Composer
########################################

binaries: composer | $(BUILD_DIR)/bin
	@echo "=== Packaging layer binaries ==="
	cp $(COMPOSER_DIR)/pandoc/pandoc-$(PANDOC_VER)-linux $(BUILD_DIR)/bin/pandoc
	chmod +x $(BUILD_DIR)/bin/pandoc
	@echo "  pandoc $(PANDOC_VER)"
	cp $(COMPOSER_DIR)/yq/yq-$(YQ_VER)-linux $(BUILD_DIR)/bin/yq
	chmod +x $(BUILD_DIR)/bin/yq
	@echo "  yq $(YQ_VER)"
	@echo "=== Building GNU Make $(MAKE_VER) (static, no guile) ==="
	curl -sfL "https://ftp.gnu.org/gnu/make/make-$(MAKE_VER).tar.gz" -o /tmp/make.tar.gz
	tar -xzf /tmp/make.tar.gz -C /tmp
	cd /tmp/make-$(MAKE_VER) && ./configure --without-guile --disable-nls LDFLAGS="-static" --quiet && make -j$$(nproc) -s
	cp /tmp/make-$(MAKE_VER)/make $(BUILD_DIR)/bin/make
	chmod +x $(BUILD_DIR)/bin/make
	@echo "  make: $$( $(BUILD_DIR)/bin/make --version | head -1)"
	curl -sfL "https://github.com/peak/s5cmd/releases/download/v$(S5CMD_VER)/s5cmd_$(S5CMD_VER)_Linux-64bit.tar.gz" -o /tmp/s5cmd.tar.gz
	tar -xzf /tmp/s5cmd.tar.gz -C $(BUILD_DIR)/bin s5cmd
	chmod +x $(BUILD_DIR)/bin/s5cmd
	@echo "  s5cmd $(S5CMD_VER)"

layer: binaries | $(BUILD_DIR)/composer
	@echo "=== Packaging Composer ==="
	cp $(COMPOSER_DIR)/Makefile $(BUILD_DIR)/composer/
	cp -r $(COMPOSER_DIR)/_artifacts $(BUILD_DIR)/composer/
	cp -r $(COMPOSER_DIR)/artifacts $(BUILD_DIR)/composer/
	mkdir -p $(BUILD_DIR)/composer/bootstrap
	cp -r $(COMPOSER_DIR)/bootstrap/dist $(BUILD_DIR)/composer/bootstrap/dist
	cp -r $(COMPOSER_DIR)/revealjs $(BUILD_DIR)/composer/revealjs
	rm -rf $(BUILD_DIR)/composer/revealjs/.git $(BUILD_DIR)/composer/revealjs/test $(BUILD_DIR)/composer/revealjs/examples
	@echo "  composer/ $$(du -sh $(BUILD_DIR)/composer/ | cut -f1)"
	@echo ""
	@echo "  Pandoc:     $(PANDOC_VER)"
	@echo "  YQ:         $(YQ_VER)"
	@echo "  Make:       $$($(BUILD_DIR)/bin/make --version 2>/dev/null | head -1 || echo 'cross-platform')"
	@echo ""
	@echo "Binaries:"
	@ls -lh $(BUILD_DIR)/bin/
	@echo ""
	@echo "Composer:"
	@du -sh $(BUILD_DIR)/composer/*/ 2>/dev/null | sort -rh
	@echo ""
	@echo "Composer _artifacts:"
	@find $(BUILD_DIR)/composer/_artifacts -type f 2>/dev/null | wc -l
	@echo " files"

########################################
# 4. Verify binary dependencies
########################################

# Check shared library dependencies for all binaries.
# Any libs not in the AL2023 base image must go in lib/ (mounted at /opt/lib).
verify: | $(BUILD_DIR)/lib
	@if ! command -v ldd >/dev/null 2>&1; then \
		echo ""; \
		echo "=== Skipping ldd check (not Linux) ==="; \
		echo "  ldd verification will run in AL2023 CI container."; \
	else \
		echo ""; \
		echo "=== Checking binary dependencies (ldd) ==="; \
		MISSING=0; \
		for bin in $(BUILD_DIR)/bin/*; do \
			NAME=$$(basename $$bin); \
			echo "--- $$NAME ---"; \
			LDD=$$(ldd $$bin 2>&1) || true; \
			if echo "$$LDD" | grep -q "not a dynamic executable\|statically linked"; then \
				echo "  static (no dependencies)"; \
			elif echo "$$LDD" | grep -q "not found"; then \
				echo "  WARNING: missing libraries:"; \
				echo "$$LDD" | grep "not found" | sed 's/^/    /'; \
				MISSING=1; \
			else \
				echo "$$LDD" | sed 's/^/  /'; \
			fi; \
		done; \
		if [ "$$MISSING" -eq 1 ]; then \
			echo ""; \
			echo "ERROR: Missing shared libraries."; \
			echo "Package them into $(BUILD_DIR)/lib/ (Lambda mounts /opt/lib on LD_LIBRARY_PATH)."; \
			exit 1; \
		fi; \
		echo ""; \
		echo "All binary dependencies satisfied."; \
	fi

########################################
# Directory targets
########################################

$(BUILD_DIR)/bin $(BUILD_DIR)/composer $(BUILD_DIR)/lib:
	mkdir -p $@

clean:
	rm -rf $(BUILD_DIR)
