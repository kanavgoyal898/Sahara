PREFIX ?= /usr/local
BINDIR ?= $(PREFIX)/bin
SOURCES := Sources Tests Package.swift

.DEFAULT_GOAL := help

.PHONY: help build test lint format install uninstall universal clean

help: ## Show available targets
	@awk 'BEGIN {FS = ":.*## "} /^[a-z-]+:.*## / {printf "  %-10s %s\n", $$1, $$2}' $(MAKEFILE_LIST)

build: ## Build a release binary for this Mac
	swift build -c release

test: ## Run all tests
	swift test

lint: ## Check formatting
	swift format lint --recursive --strict $(SOURCES)

format: ## Format sources in place
	swift format format --in-place --recursive $(SOURCES)

install: build ## Install sahara to $(BINDIR) (override with PREFIX=...)
	install -d "$(BINDIR)"
	install -m 0755 .build/release/sahara "$(BINDIR)/sahara"
	@echo "Installed $(BINDIR)/sahara"

uninstall: ## Remove sahara from $(BINDIR)
	rm -f "$(BINDIR)/sahara"

UNIVERSAL_FLAGS := -c release --arch arm64 --arch x86_64

universal: ## Build a universal (arm64 + x86_64) binary into dist/sahara
	swift build $(UNIVERSAL_FLAGS)
	install -d dist
	install -m 0755 "$$(swift build $(UNIVERSAL_FLAGS) --show-bin-path)/sahara" dist/sahara
	@lipo -info dist/sahara

clean: ## Remove build artifacts
	swift package clean
	rm -rf dist
