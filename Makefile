# Selûne — Unified Developer Entry Point (Makefile)
# Delegates to ./bin/selune as the single source of truth.

SHELL := /usr/bin/env bash
.DEFAULT_GOAL := help

SELUNE ?= ./bin/selune
PORT ?= 8780
PLAY_PORT ?= 8765
LIB ?=
PKG ?=
ARGS ?=

.PHONY: help doctor doctor-json setup-vendor verify-vendor hello test \
        agentic mcp cells mars mars-self-test mars-verify-checklist build-mars prove docs play e2e verify-site \
        wiki wiki-lint wiki-index wiki-sim

help: ## Show all Selûne recipes
	@echo "Selûne — MoonBit 1.0 RC1 Agentic Programming Platform"
	@echo "Single source of truth: ./bin/selune (also mirrored in justfile)"
	@echo ""
	@awk 'BEGIN {FS = ":.*## "; printf "Usage: make <target> [VAR=value]\n\n"} \
	  /^##@/ { printf "\n%s\n", substr($$0, 5) } \
	  /^[a-zA-Z0-9_-]+:.*## / { printf "  %-16s %s\n", $$1, $$2 }' $(MAKEFILE_LIST)
	@echo ""
	@echo "Examples:"
	@echo "  make doctor"
	@echo "  make hello"
	@echo "  make test LIB=cli"
	@echo "  make prove PKG=libs/queue/proofs"
	@echo "  make mars ARGS='--help'"
	@echo "  make docs PORT=8780"

##@ Getting Started & Environment
doctor: ## Probe Tier 0/1/2 tools, toolchain.lock & vendor checkouts
	@$(SELUNE) doctor

doctor-json: ## Emit machine-readable JSON diagnostics from scripts/doctor.sh
	@$(SELUNE) doctor --json

setup-vendor: ## Fetch pinned third-party MoonBit syntax vendor repositories
	@$(SELUNE) setup-vendor

verify-vendor: ## Verify pinned vendor repositories without modifying disk or network
	@$(SELUNE) setup-vendor --verify-only

hello: ## Run the 60-second starter project (examples/hello-selune)
	@$(SELUNE) hello

##@ Testing & Formal Verification
test: ## Run `moon test --frozen --deny-warn` (all libs, or pass LIB=cli)
	@$(SELUNE) test $(LIB)

prove: ## Run `moon prove` (default queue + ledgerflow, or pass PKG=...)
	@$(SELUNE) prove $(PKG)

e2e: ## Run pure-MoonBit end-to-end beta verification suite (benchmark/mbt)
	@$(SELUNE) e2e $(ARGS)

bench: ## Run pure-MoonBit 810-trial paired A-G benchmark (benchmark/mbt)
	@$(SELUNE) bench $(ARGS)

verify-site: ## Verify site/ in headless Chromium via pure-MoonBit JS verifier (site/verify_mbt)
	@$(SELUNE) verify-site $(ARGS)

verify-mars-site: ## Verify mars-site/ WebGL2 Orrery via pure-MoonBit JS verifier (mars-site/verify_mbt)
	@$(SELUNE) verify-mars-site $(ARGS)

init: ## Bootstrap fork/repo agent & adapter config (scripts/selune-init.sh)
	@$(SELUNE) init $(ARGS)

adapter: ## Validate/list/resolve Language & Library adapters (pure MoonBit libs/adapter)
	@$(SELUNE) adapter $(ARGS)

##@ Platform & Agent Tools
agentic: ## Invoke `agentic` semantic CLI (pass ARGS='...')
	@$(SELUNE) agentic $(ARGS)

mcp: ## Invoke stateless MCP 2026-07-28 server (pass ARGS='...')
	@$(SELUNE) mcp $(ARGS)

cells: ## Invoke worktree cells controller (pass ARGS='...')
	@$(SELUNE) cells $(ARGS)

mars: ## Invoke native MoonBit MARS 1.0 CLI (pass ARGS='...')
	@$(SELUNE) mars $(ARGS)

mars-self-test: ## Run pure MoonBit MARS 1.0 self-test suite
	@$(SELUNE) mars self-test

mars-verify-checklist: ## Run pure MoonBit 10-step MARS 1.0 checklist verifier
	@$(SELUNE) mars verify-checklist $(ARGS)

build-mars: ## Build native MoonBit release binary for libs/mars
	@PATH="$${MOON_HOME:-$$HOME/.moon}/bin:$$PATH" bash -euo pipefail -c \
	  'cd libs/mars && moon build --frozen --target native --release --deny-warn cmd'

##@ Knowledge Base (llm-wiki & SIM)
wiki: ## Invoke llm-wiki helper (pass ARGS='status|lint|index|query ...|log|sim')
	@$(SELUNE) wiki $(ARGS)

wiki-lint: ## Lint llm-wiki/ knowledge base & Self-Improvement Memory (read-only)
	@$(SELUNE) wiki lint

wiki-index: ## Rebuild llm-wiki/wiki/index.md and run structural lint
	@$(SELUNE) wiki index --rebuild

wiki-sim: ## Display SIM.md summary and run Self-Improvement Memory lint
	@$(SELUNE) wiki sim

##@ Documentation & Interactive Demos
docs: ## Serve documentation site locally (default 127.0.0.1:8780, override PORT=)
	@$(SELUNE) docs $(PORT)

play: ## Launch SelûneCraft WebGL2 voxel sandbox (default 127.0.0.1:8765, override PLAY_PORT=)
	@$(SELUNE) play $(PLAY_PORT)
