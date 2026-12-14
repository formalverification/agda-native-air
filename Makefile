# =============================================================================
# Makefile
# -----------------------------------------------------------------------------
#
# @file agda-native-air/Makefile
# @version 1.0
#
# Description
# -----------
# The top-level Makefile for the agda-native-air project.
#
# Purpose
# -------
#   A single CLI to run the end-to-end loop:
#     1) Extract  (Scala)         : .agda -> raw JSON / JSONL
#     2) Transform (Scala)        : raw JSON -> ML rows (JSONL)
#     3) ETL (Spark or PyArrow)   : JSONL -> Parquet features
#     4) Train (Python)           : features -> model checkpoint
#     5) Serve                    : [archived — see experiments/archive/]
#     6) Bench (AgdaDojang)         : verify suggestions in Agda
#
# Usage
# -----
# Run `make help` to see a list of make targets, optional flags and parameters.
#
# =============================================================================

# =============================================================================
# GLOBAL CONFIGURATION

SHELL := /bin/bash

# A bare `make` prints the target list.  Without this line the default goal is
# whichever rule GNU make reads first, and since 2026-03 that was the file rule
# for $(LIB_MODULES_FILE) below, so a bare `make` type-checked all of
# agda-algebras in another repository's checkout and built nothing here.
.DEFAULT_GOAL := help

# ------------------------------------------------------------------------------
# PYTHON
PY                ?= python3
PROJECT_ROOT      := $(PWD)
VENV              ?= $(PROJECT_ROOT)/ml-pipeline/.venv
PIP               ?= $(VENV)/bin/pip
PYTHON            ?= $(VENV)/bin/python
UVICORN           ?= $(VENV)/bin/uvicorn
PY_RUN             = env LD_LIBRARY_PATH="$(WHEEL_LD_LIBRARY_PATH):$$LD_LIBRARY_PATH" $(PYTHON)
#
# --- Environment / venv strategy ---
# USE_VENV=0          : assume we've already activated an env (conda, Nix shell, etc.)
# USE_VENV=1 (default): create/use project-local venv at $(VENV)
USE_VENV ?= 1
ifeq ($(USE_VENV),0)
  PYTHON := $(PY)
  VENV_DEPS :=
else
  VENV_DEPS := $(VENV)
endif
#
# --- Python / pip knobs ---
PIP_QUIET     ?= -q
REQS_FILE     ?= ml-pipeline/python/requirements.txt
CI_SKIP_ML ?= 0
# In CI we run Python tests in the dedicated python job; skip torch/venv here.
#
# --- Torch install mode ---
TORCH_MODE ?= cpu
ifeq ($(TORCH_MODE),cpu)
  TORCH_INDEX   ?= https://download.pytorch.org/whl/cpu
  TORCH_SPEC    ?= torch
  TORCH_INSTALL ?= $(PIP) install $(PIP_QUIET) --prefer-binary $(TORCH_SPEC) --extra-index-url $(TORCH_INDEX)
else ifeq ($(TORCH_MODE),pypi)
  TORCH_SPEC    ?= torch
  TORCH_INSTALL ?= $(PIP) install $(PIP_QUIET) --prefer-binary $(TORCH_SPEC)
else ifeq ($(TORCH_MODE),skip)
  TORCH_INSTALL ?= true
endif


# ------------------------------------------------------------------------------
# ML Benchmark Settings
TOP               ?= 20
K                 ?= 10
SPLIT             ?= 90
MIN_TYPE_LEN      ?=0
MIN_PROOF_LEN     ?=0

# ------------------------------------------------------------------------------
# SCALA/SPARK
#
# Spark local[*] can saturate all cores and starve Cats Effect / OS scheduling.
# Default to a smaller local[N]; override as needed:
#   make extract-lib EXTRACT_SPARK_MASTER=local[8]
EXTRACT_SPARK_MASTER ?= local[4]
# You can also tune extractor parallelism at the CLI (make target may already have PARALLELISM)
# PARALLELISM ?= 12
#
# Logging (log4j2): Spark 3.x uses log4j2; we force a repo-wide config to limit console output.
LOG4J2_CONFIG ?= $(PROJECT_ROOT)/configs/log4j2.properties
SBT ?= sbt
SBT_FLAGS ?= -Dsbt.supershell=false
SBT_DEBUG ?= 0
ifeq ($(SBT_DEBUG),1)
  SBT_FLAGS += -debug
endif
SBT_FLAGS_DEBUG ?= -error -no-colors -batch -Dsbt.supershell=false -debug
PAR ?= $(shell nproc 2>/dev/null || echo 8)
JMO := --add-opens=java.base/java.io=ALL-UNNAMED \
	   --add-opens=java.base/sun.nio.ch=ALL-UNNAMED \
	   --add-opens=java.base/sun.nio.cs=ALL-UNNAMED \
	   --add-opens=java.base/sun.security.action=ALL-UNNAMED \
	   --add-opens=java.base/sun.util.calendar=ALL-UNNAMED \
	   --add-opens=java.security.jgss/sun.security.krb5=ALL-UNNAMED \
	   -Dlog4j.configurationFile=$(LOG4J2_CONFIG)
SPARK_SUBMIT ?= spark-submit
UVICORN ?= uvicorn
#
# pick up JAVA_HOME if it’s set by nix develop, else fail loudly
SBT_JAVA_HOME ?= $(JAVA_HOME)
SBT_RUNNER    ?= $(PROJECT_ROOT)/scripts/run-sbt.sh
#
# Add log4j2 config to the JVM options we already pass through JAVA_TOOL_OPTIONS.
# Note: log4j2 uses the system property name 'log4j.configurationFile'
JMO_LOGGING := $(JMO)
#
# helper: run sbt on a specific JDK (also forces PATH so spawned java matches)
define run_sbt_on_jdk
  env JAVA_HOME="$(SBT_JAVA_HOME)" \
      PATH="$(SBT_JAVA_HOME)/bin:$$PATH" \
      JAVA_TOOL_OPTIONS="$(JMO)" \
      sbt -java-home "$(SBT_JAVA_HOME)" $(1)
endef
#



# ------------------------------------------------------------------------------
# PROJECT DIRS
DATA                    := $(PROJECT_ROOT)/data
RAW_JSON                ?= $(DATA)/agda-example.json
DATA_TRAIN              ?= $(DATA)/train.jsonl
TRAIN_DATA              ?= $(DATA_TRAIN)
DATA_A2T_SIMPLE         ?= $(DATA)/a2t.simple.jsonl
SAMPLE_JSONL            ?= $(DATA)/sample.jsonl
DATA_FILTERED           ?= $(DATA)/train.filtered.jsonl
DATA_FINE_TUNE          ?= $(DATA)/finetune.jsonl
DATA_STDLIB             ?= $(DATA)/train-stdlib-2.2.jsonl
DATA_ALGEBRAS           ?= $(DATA)/train-algebras.jsonl
DATA_CATEGORIES         ?= $(DATA)/train-categories.jsonl
DATA_ALGEBRAS_RAW       ?= $(DATA)/agda-algebras/raw
DATA_ALGEBRAS_JSON      ?= $(DATA)/agda-algebras/json
JSONL_IN                ?= $(DATA_ALGEBRAS_RAW)
JSONL_OUT               ?= $(DATA_ALGEBRAS_RAW)/processed
AGDA_DATA               ?= $(DATA)/agda

# ------------------------------------------------------------------------------
# Nix wrappers that are immune to LD_LIBRARY_PATH poisoning
NIX ?= nix
HASH := \#
# When we run nested `nix develop` from inside a shell that sets LD_LIBRARY_PATH
# (e.g. the default dev shell), nix/curl can explode due to openssl symbol mismatches.
NIX_CLEAN_ENV := env -u LD_LIBRARY_PATH -u DYLD_LIBRARY_PATH
NIX_BACKEND := $(NIX_CLEAN_ENV) $(NIX) develop .$(HASH)backend -c bash -lc
NIX_ALL     := $(NIX_CLEAN_ENV) $(NIX) develop .$(HASH)all     -c bash -lc

# Allow CI to force “no nix”, but also auto-fallback if nix isn't installed.
BACKEND_USE_NIX ?= 1
define run_backend
  if [ "$(BACKEND_USE_NIX)" = "1" ] && command -v "$(NIX)" >/dev/null 2>&1; then \
    $(NIX_BACKEND) '$(1)'; \
  else \
    bash -lc '$(1)'; \
  fi
endef
# ------------------------------------------------------------------------------


# ------------------------------------------------------------------------------
# CORPUS EXTRACTION
#
# Outputs under: data/agda-algebras/
LIB_NAME            ?= agda-algebras
LIB_DATA_ROOT       ?= $(DATA)/$(LIB_NAME)
LIB_OUT_ROOT        ?= $(LIB_DATA_ROOT)
LIB_RAW_DIR         ?= $(LIB_DATA_ROOT)/raw
LIB_RAW_ROOT        ?= $(LIB_RAW_DIR)
LIB_JSONL_DIR       ?= $(LIB_RAW_DIR)/jsonl
LIB_LOG_DIR         ?= $(LIB_RAW_DIR)/logs
LIB_MANIFEST_DIR    ?= $(LIB_DATA_ROOT)/manifests
#
# Corpus spec (modules list)
LIB_CORPUS_META_DIR ?= $(DATA)/corpora-metadata/$(LIB_NAME)
LIB_MODULES_FILE    ?= $(LIB_CORPUS_META_DIR)/everything-modules.txt
#
# Extraction inputs
LIB_SRC_DIR         ?= $(AGDA_ALGEBRAS_SRC)
LIB_AGDA_DIR        ?= $(AGDA_LIB_DIR)          # directory containing Agda libraries/defaults file
LIB_PAR             ?= $(PAR)
LIB_RESUME          ?= $(RESUME)
#
# Ensure modules file exists (or generate it).
# Existing target writes into $(AGDA_LIB_METADATA_OUT) and produces everything-modules.txt
$(LIB_MODULES_FILE): agda-algebras-metadata
	@test -s "$(LIB_MODULES_FILE)" || { \
	  echo "ERROR: modules file missing/empty: $(LIB_MODULES_FILE)"; \
	  exit 1; \
	}
#

# -- Strux driver (Scala) --
STRUX_DRIVER            := $(PROJECT_ROOT)/strux-driver
STRUX_DRIVER_DIR        ?= $(STRUX_DRIVER)
STRUX_DRIVER_RESOURCES  := $(STRUX_DRIVER)/src/test/resources

# -- ML pipeline --
ML_PIPE                 := $(PROJECT_ROOT)/ml-pipeline
ML_PIPE_DATA            := $(ML_PIPE)/data
ML_PIPE_FEATURES        := $(ML_PIPE)/features
ML_PIPE_MODELS          := $(ML_PIPE)/models
ML_PIPE_PY              ?= $(ML_PIPE)/python
ML_PIPE_API             ?= $(ML_PIPE_PY)/api
ML_PIPE_PY_MODEL        ?= $(ML_PIPE_PY)/model
ML_PIPE_PY_SCRIPTS      ?= $(ML_PIPE_PY)/scripts

# -- Example input / A2T defaults --
AGDA_FILE               ?= agda-example
EXAMPLE_AGDA            ?= $(AGDA_DATA)/$(AGDA_FILE).agda
EXTRACT_INPUT           ?= $(EXAMPLE_AGDA)
A2T_JSON_INPUT          ?= $(STRUX_DRIVER_RESOURCES)/struxdriver/$(AGDA_FILE).json
A2T_OUT                 ?= $(PROJECT_ROOT)/target/a2t.simple.jsonl

# -- Columnar features -- (Parquet)
TRAIN_PARQUET           ?= $(ML_PIPE_FEATURES)/train.parquet

# -- Model checkpoint -- (PyTorch by default).
MODEL_CKPT              ?= $(ML_PIPE_MODELS)/model.pt

# -------------------------------------------------------------------------------
# AgdaJsonlDriver args:
# For passing arguments to Scala programs with helper so $$AGDA_JSON_BIN expands in
# shell, but is a single arg in sbt:
#   - AGDA_JSONL_ARGS_BASE: required args (do not override)
#   - AGDA_JSONL_ARGS: extra args appended by caller (safe), e.g. "--format human"
# -------------------------------------------------------------------------------
AGDA_STDLIB_ROOT        ?= $(HOME)/git/LANG/AGDA/agda-stdlib-2.2
AGDA_STDLIB_SRC         ?= $(AGDA_STDLIB_ROOT)/src
AGDA_ALGEBRAS_ROOT      ?= $(HOME)/git/ualib/agda-algebras/master
AGDA_ALGEBRAS_SRC       ?= $(AGDA_ALGEBRAS_ROOT)/src
AGDA_CATEGORIES_ROOT    ?= $(HOME)/git/LANG/AGDA/agda-categories
AGDA_CATEGORIES_SRC     ?= $(AGDA_CATEGORIES_ROOT)/src
#
# -- agda_lib_metadata.py is a script for generating metadata about Agda libraries
AGDA_LIB_METADATA_SCRIPT    := $(PROJECT_ROOT)/scripts/python/agda_lib_metadata.py
AGDA_LIB_METADATA_OUT       ?= $(DATA)/corpora-metadata/agda-algebras
AGDA_ALGEBRAS_MODULES_FILE  ?= $(AGDA_LIB_METADATA_OUT)/everything-modules.txt
#
# The metadata script runs `agda --dependency-graph`, so it needs an Agda that
# can see BOTH the pinned standard-library and agda-dojang.  The `agda` binary
# on PATH inside a dev shell resolves libraries against its own nix-store
# libraries file, which knows nothing about agda-dojang; only the project-local
# file the flake shellHook writes does.  Pass it explicitly rather than relying
# on the shell's `agda` wrapper function, which a Python subprocess cannot see.
# Honours an inherited AGDA_LIBRARIES_FILE, and is simply omitted when the file
# does not exist (outside a dev shell).
AGDA_LIBRARIES_FILE         ?= $(AGDA_LIB_DIR)/libraries
AGDA_LIBRARIES_FILE_ARG      = $(if $(wildcard $(AGDA_LIBRARIES_FILE)),--libraries-file $(AGDA_LIBRARIES_FILE),)
#
# What the driver calls "--agda-dir".
# Should be "directory containing the Agda libraries file".
# flake.nix writes: $(PROJECT_ROOT)/agda/libraries
AGDA_DOJANG             := $(PROJECT_ROOT)/agda-dojang
AGDA_DOJANG_AGDA        ?= $(AGDA_DOJANG)/agda
AGDA_DOJANG_AGDA_APPLY  ?= $(AGDA_DATA)/ApplyDemo.agda
AGDA_LIB_DIR            ?= $(PROJECT_ROOT)/agda
AGDA_STRUX_DIR          ?= $(PROJECT_ROOT)/agda-strux
AGDA_MCP_DIR            ?= $(PROJECT_ROOT)/agda-mcp
#
# Resolve agda-json executable path from backend shell.
# Important: nix shell hooks print banners to stdout; filter to the last line
# that ends with "agda-json".
define RESOLVE_AGDA_JSON_BIN
  AGDA_JSON_BIN="$$( \
    $(call run_backend,cd "$(AGDA_STRUX_DIR)" && cabal list-bin exe:agda-json) \
      | tr -d '\r' \
      | awk '/agda-json$$/ {p=$$NF} END {print p}' \
  )"; \
  test -n "$$AGDA_JSON_BIN" || { \
    AGDA_JSON_BIN="$$(command -v agda-json 2>/dev/null || true)"; \
  }; \
  test -n "$$AGDA_JSON_BIN" || { echo "ERROR: could not resolve agda-json path"; exit 1; }
endef

AGDA_JSON_BIN_ARG = "$$AGDA_JSON_BIN"

# -- FAIL FAST KNOB --
# agda-jsonl extractor **continues on failures** unless `FAIL_FAST=1`
# Makefile alias: use `FAIL_FAST=1` for `AGDA_JSONL_FAIL_ON_ERROR=1`.
AGDA_JSONL_FAIL_ON_ERROR ?= $(if $(filter 1,$(FAIL_FAST)),true,false)
# If FAIL_FAST=1, force fail-on-error true. This lets us do:
# `make extract-lib FAIL_FAST=1` and otherwise default continues-on-error.

AGDA_JSONL_ARGS ?=
AGDA_JSONL_ARGS_BASE = \
  --project-root $(PROJECT_ROOT) \
  --agda-dir $(AGDA_LIB_DIR) \
  --src-dir $(LIB_SRC_DIR) \
  --modules-file $(LIB_MODULES_FILE) \
  --out-dir $(LIB_RAW_ROOT) \
  --agda-json $(AGDA_JSON_BIN_ARG) \
  --parallelism $(PAR) \
  --runner spark \
  --spark-master $(EXTRACT_SPARK_MASTER) \
  --fail-on-error $(AGDA_JSONL_FAIL_ON_ERROR) \
  $(if $(filter 0,$(RESUME)),--no-resume,)

# =============================================================================


# ------------------------------------------------------------------------------
# PHONY target list
PHONY_TARGETS := env diag _ensure-dirs check check-nix audit audit-nix test \
                 _check-sbt _check-python _check-spark _check-java-home _check-etl-agda-algebras-contract \
                 extract-lib extract-lib-nix extract-lib-smoke extract-lib-smoke-nix \
                 extract-algebras-backend extract-algebras agda-algebras-metadata metadata \
                 corpus corpus-nix corpus-assemble corpus-stats corpus-mcp-smoke \
                 corpus-stdlib corpus-stdlib-nix \
                 test-scripts-python field-reports-index field-reports-test \
                 build-agda-json show-agda-json-bin backend-test backend-smoke backend-clean \
                 agda-mcp-build agda-mcp-test agda-mcp-smoke agda-mcp-launcher-smoke agda-mcp-launch-time agda-mcp-serve agda-mcp-clean \
                 lane-give-parity auto-floor \
                 extract extract-stdlib extract-categories transform a2t \
                 etl-test etl-test-preprocess-agda etl etl-agda-algebras \
                 etl-agda-algebras-smoke train-retrieval-smoke eval-proof-completion-smoke-retrieval \
                 bench filter test-strux-driver \
                 train-jsonl train-jsonl-sample train-jsonl-head \
                 dataset-stats dataset-stats-sample premise-eval-quick-sample premise-eval premise-eval-quick \
                 smoke smoke-nix gen-sample smoke-sample test-ml-pipeline test-agda-dojang test-all test-integration \
                 extract-algebras-legacy extract-lib-old clean wipe tree probe-all \
                 eval-proof-completion eval-proof-completion-smoke demo-proof-completion \
                 demo demo-data demo-site demo-check demo-clean \
                 site site-serve site-check site-test site-pins-check site-clean _check-mkdocs \
                 test-agda-dojang-integration \
                 project-lint project-update project-update-check _check-ghproject

.PHONY: $(PHONY_TARGETS)


# =========================================================================================
# Section 0 — ci/backend
# =========================================================================================
# ------------------------------------------------------------------------------
# CI smoke target
#
# Use this to verify CI will pass before pushing.
#
# Usage:
#   make ci-smoke                    # run all four lanes
#   make ci-smoke CI_SKIP_ML=1       # skip Python (e.g., no venv yet)
#
# NOTE: CI now uses Nix + Cachix for the Haskell backend (same as the
# agda-dojang-eval lane) with the GHC of `nix develop .#backend` (9.12.2).  For
# local backend runs, two modes
# are supported:
#   1.  From outside Nix: `make backend-test` auto-wraps via `nix develop .#backend`
#       (BACKEND_USE_NIX=1, the default).
#   2.  Already inside `nix develop .#backend`: set BACKEND_USE_NIX=0 to avoid nesting.
# CI uses mode 2 because the outer invocation is `nix develop`.
# ------------------------------------------------------------------------------
.PHONY: ci-smoke
ci-smoke: ci-smoke-scala ci-smoke-etl ci-smoke-python ci-smoke-haskell
	@echo "✅ ci-smoke: all four lanes passed."

.PHONY: ci-smoke-scala
ci-smoke-scala: _check-sbt
	@echo "── [ci-smoke] Lane 1/4: Scala strux-driver tests ──"
	cd $(STRUX_DRIVER) && $(SBT) -v test

.PHONY: ci-smoke-etl
ci-smoke-etl: _check-sbt
	@echo "── [ci-smoke] Lane 2/4: Scala ml-pipeline ETL smoke ──"
	cd $(ML_PIPE) && $(SBT) -v "project etl" "testOnly etl.PreprocessAgdaSpec"
	$(MAKE) --no-print-directory etl-proof-completion-dataset-smoke PROOF_COMPLETION_SMOKE_LIMIT=200

.PHONY: ci-smoke-python
ci-smoke-python:
ifeq ($(CI_SKIP_ML),1)
	@echo "── [ci-smoke] Lane 3/4: Python ml-pipeline tests (SKIPPED — CI_SKIP_ML=1) ──"
else
	@echo "── [ci-smoke] Lane 3/4: Python ml-pipeline tests ──"
	@cd $(ML_PIPE) && \
	  if [ -d python/tests ] && find python/tests \( -name 'test_*.py' -o -name '*_test.py' \) -print -quit | grep -q .; then \
	    $(PY) -m pytest -q python/tests; \
	  else \
	    echo "  No Python tests found; skipping."; \
	  fi
endif

.PHONY: ci-smoke-haskell
ci-smoke-haskell:
	@echo "── [ci-smoke] Lane 4/4: Haskell agda-strux tests ──"
	$(MAKE) --no-print-directory backend-test BACKEND_TEST_KEEP=0
# ------------------------------------------------------------------------------




# =========================================================================================
# Section 1 — Core / current extraction + tests (top of file)
# =========================================================================================
#
# The targets that form the core of the project; they should always be up-to-date.
#
# + 1.1. `help`
# + 1.2. `env/diag`
# + 1.3. nix wrappers
# + 1.4. backend build/test (`build-agda-json`, `backend-test`, `backend-smoke`)
# + 1.5. strux-driver tests
# + 1.6. `extract-lib` + `extract-lib-smoke` (our current extraction path)
# + 1.7. `check`, `check-nix`, `audit`, `audit-nix`, `extract-e2e`
#
# --------------------------------------------------------------------------
# 1.1. `help`, `env/diag`
help:
	@echo ""
	@echo "agda-native-air top-level targets:"
	@echo "  make test                        - Run Scala unit tests in strux-driver/"
	@echo "  make test-all                    - Run Scala, Python, and AgdaDojang tests (if available)"
	@echo "  make metadata                    - Generate metadata for agda-algebras"
	@echo "  make extract                     - strux-driver: .agda|dir -> $(DATA_TRAIN)"
	@echo "  make transform                   - strux-driver: Agda2Train JSON -> $(A2T_OUT)"
	@echo "  make a2t                         - strux-driver: legacy Agda2Train JSON -> $(DATA_A2T_SIMPLE)"
	@echo "  make etl                         - Spark ETL (JSONL -> Parquet) -> $(TRAIN_PARQUET)"
	@echo "  make etl-agda-algebras           - Config-driven ETL for agda-algebras -> ml-pipeline/data/agda-algebras/"
	@echo "  make etl-agda-algebras-smoke     - Fast deterministic ETL slice (CI-friendly)"
	@echo "  make corpus / corpus-nix         - Assemble corpus + coverage + provenance + stats -> $(CORPUS_OUT_DIR)"
	@echo "  make corpus-assemble             - Merge per-module JSONL; write coverage.json + provenance.json"
	@echo "  make corpus-stats                - Summary statistics -> stats.json + stats.md"
	@echo "  make corpus-mcp-smoke            - Drive agda-mcp's search tools against the assembled corpus"
	@echo "  make corpus-stdlib / -nix        - Extract + package the pinned Nix-store agda-stdlib corpus (issue 123)"
	@echo "  make mine-compositions           - Mine composition-tier candidates from the agda-algebras corpus (issue 160)"
	@echo "  make test-scripts-python         - pytest scripts/python/tests"
	@echo "  make field-reports-index         - Print a table of every field report's header (docs/field-reports)"
	@echo "  make field-reports-test          - Test scripts/python/field_report.py and every committed field report"
	@echo "  make etl-test                    - Run all Scala ETL tests (ml-pipeline/etl)"
	@echo "  make etl-test-preprocess-agda    - Run ETL smoke test (etl.PreprocessAgdaSpec)"
	@echo "  make etl-proof-completion-smoke  - Build proof-completion dataset from fixture JSONL + validate"
	@echo "  make train-retrieval-smoke       - Train a deterministic artifact from smoke dataset; write canonical pickle."
	@echo "  make eval-proof-completion-smoke-retrieval - Run existing smoke evaluator using retrieval policy + model artifact."
	@echo "  make bench                       - Run AgdaDojang tiny benchmark"
	@echo "  make agda-mcp-smoke              - Build agda-mcp + JSON-RPC round-trip sanity (fast)"
	@echo "  make agda-mcp-test               - Full agda-mcp cabal test (unit + corpus + Agda integration)"
	@echo "  make agda-mcp-launcher-smoke     - scripts/run-server.sh anchors the server where the client started it (issues #242, #249)"
	@echo "  make agda-mcp-launch-time        - Launch to initialize, through the shell and without it (issue #249)"
	@echo "  make agda-mcp-build / -serve / -clean - Build / launch / clean the agda-mcp server"
	@echo "  make lane-give-parity            - Replay committed candidates through both lanes (issue #163)"
	@echo "  make auto-floor                  - Agda's own proof search on every obligation, judged by fill_hole (issue 205)"
	@echo "  make project-update              - Refresh docs/GITHUB_PROJECT.md generated regions from GitHub"
	@echo "  make project-update-check        - Report whether docs/GITHUB_PROJECT.md is stale (no write)"
	@echo "  make project-lint                - Validate docs/GITHUB_PROJECT.md structure (offline)"
	@echo "  make eval-benchmark              - Typecheck all benchmark gold solutions -> JSON report"
	@echo "  make eval-benchmark-smoke        - CI slice (one obligation per difficulty tier per benchmark tier) + determinism check"
	@echo "  make proof-search-single-step    - Proof-search P0: k stub candidates vs one M1-5 obligation (PROOF_SEARCH_ID)"
	@echo "  make proof-search-split          - Proof-search P0: full M1-5 sweep + oracle-vs-proposal timing split (issue 113)"
	@echo "  make proof-search-it             - Proof-search P0: live two-obligation regression vs the real agda-mcp"
	@echo "  make proof-search-loop           - Proof-search P1/P2: M1-5 beam search, per-tier solve counts (issues 122/123; PROOF_SEARCH_AUTO=closer|hints, issue 206)"
	@echo "                                     P2 knobs: PROOF_SEARCH_PROPOSER=retrieval PROOF_SEARCH_CORPUS=… PROOF_SEARCH_RETRIEVE_K=8 PROOF_SEARCH_EXCLUDE=on PROOF_SEARCH_SCORER=token-overlap"
	@echo "  make proof-search-recall         - Proof-search: offline recall@k of each row's target lemmas per scorer, no server (issue 19)"
	@echo "                                     PROOF_SEARCH_RECALL_REPORT=<run>/report.json PROOF_SEARCH_CORPUS=… PROOF_SEARCH_RECALL_SCORERS=a,b"
	@echo "  make proof-search-loop-it        - Proof-search P1: live full-search regression vs the real agda-mcp"
	@echo "  make proof-search-retrieval-it   - Proof-search P2: live corpus-tool transport test (issue 123)"
	@echo "  make agent-bench                 - Agent-in-the-loop: a frontier model over the benchmark with AGENT_BENCH_ARM=mcp|shell|both, AGENT_BENCH_EXPOSE=tool,..., AGENT_BENCH_PRICES=table.json (issues 154, 162, 191, 237)"
	@echo "  make agent-bench-rejudge         - Re-judge an existing agent-bench run from its archived final files and transcripts (pass the run's own AGENT_BENCH_IDS)"
	@echo "  make agent-bench-it              - Agent-bench: the judge's Agda typecheck gate against a committed gold and obligation"
	@echo "  make agent-bench-archive         - Copy a quoted agent-bench run (report, rows, prompts, transcripts, final files) under reports/agent-bench/"
	@echo "  make demo                        - Build the demo site from reports/agent-bench/ (issue 85): demo-data then demo-site"
	@echo "  make demo-data                   - Demo site: archive -> $(DEMO_DATA_DIR) (checks the table against ADR 0001 section 9)"
	@echo "  make demo-check                  - Demo site: check the page's two section 9 tables against ADR 0001, from the run reports alone, writing nothing (issue 215)"
	@echo "  make demo-site                   - Demo site: $(DEMO_DATA_DIR) + web/assets -> $(DEMO_SITE_DIR)/index.html"
	@echo "  make demo-clean                  - Remove $(DEMO_DATA_DIR) and $(DEMO_SITE_DIR)"
	@echo "  make site                        - Build the project site (issue 169): demo, then MkDocs --strict -> $(SITE_OUT_DIR)/ (needs mkdocs: nix develop .#site)"
	@echo "  make site-serve                  - Serve the site locally with live reload (mkdocs serve on 127.0.0.1:$(SITE_PORT))"
	@echo "  make site-check                  - Check $(SITE_OUT_DIR)/: nothing fetched off-origin on any page, every link resolves"
	@echo "  make site-test                   - Run the demo and site test suites (scripts/python/tests/test_demo_*.py, test_site_*.py)"
	@echo "  make site-pins-check             - Check requirements.txt against this Python environment (run inside nix develop .#site)"
	@echo "  make site-clean                  - Remove $(SITE_OUT_DIR)"
	@echo "  make tree                        - Pretty tree view"
	@echo "  make wipe                        - Remove generated artifacts"
	@echo ""
	@echo "Tips:"
	@echo "  - Run inside 'nix develop' to pin Agda/Scala/Python/Spark."
	@echo "  - Override tools, e.g.:"
	@echo "      'SBT=csbt make extract'"
	@echo "      'EXTRACT_INPUT=agda-dojang/agda make extract'"
	@echo "  - Run in normal (quiet-ish) mode: make extract"
	@echo "  - Run in verbose sbt debug mode:  make extract SBT_DEBUG=1"
	@echo ""
	@echo "Knobs (override on the CLI):"
	@echo "  USE_VENV=1 (default)  -> use project venv at $(VENV)"
	@echo "  USE_VENV=0            -> use whatever '$(PY)' points to (e.g. conda env)"
	@echo "  TORCH_MODE=cpu        -> torch CPU wheels from official index (default)"
	@echo "  TORCH_MODE=pypi       -> torch from PyPI (CUDA wheels if available)"
	@echo "  TORCH_MODE=skip       -> don't touch torch at all"
	@echo "  PIP_QUIET=-q (default) or PIP_QUIET= for full pip output"
	@echo ""
#
# -------------------------------------------------------------------------------
# + 1.2. `env/diag` (Environment setup and diagnostics)
#
# Print versions of key tools, python runtime info, etc.
env diag: $(VENV_DEPS)
	@echo "================ Environment diagnostics ================"
	@echo "📦 Project root : $(PROJECT_ROOT)"
	@echo "🛠  USE_VENV     : $(USE_VENV)"
	@echo "🔥 TORCH_MODE   : $(TORCH_MODE)"
	@echo ""
	@echo "→ sbt / Scala:"
	@$(SBT) --version 2>/dev/null || echo "  (sbtVersion failed)"
	@echo ""
	@echo "→ Spark:"
	@$(SPARK_SUBMIT) --version 2>/dev/null | head -n 1 || echo "  (spark-submit not found)"
	@echo ""
	@echo "→ Agda:"
	@agda --version 2>/dev/null || echo "  (agda not found on PATH)"
	@echo ""
	@echo "→ Python (outer):"
	@$(PY) -c 'import sys; print(sys.version)' 2>/dev/null || echo "  ($(PY) not available)"
	@echo ""
	@echo "→ Python / torch runtime (training Python):"
	@$(PY_RUN) $(ML_PIPE_PY_SCRIPTS)/inspect_runtime.py 2>/dev/null || echo "  (could not run inspect_runtime.py)"
	@echo "========================================================="
#
# --- Create directories we write to (defensive) -----------------------------
_ensure-dirs:
	@mkdir -p $(DATA) $(ML_PIPE_FEATURES) $(ML_PIPE_MODELS)
#
# Tool checks
_check-log4j2:
	@set -euo pipefail; \
	[ -f "$(LOG4J2_CONFIG)" ] || { \
	  echo "❌ ERROR: missing log4j2 config: $(LOG4J2_CONFIG)"; \
	  echo "   Expected a shared Spark log config at conf/log4j2.properties"; \
	  exit 2; \
	}
#
_check-sbt: _check-log4j2
	@command -v $(SBT) >/dev/null || { echo "ERROR: sbt not found. Install or enter 'nix develop'."; exit 1; }
#
_check-python:
	@command -v $(PY) >/dev/null || { \
	  echo "ERROR: $(PY) not found. Install Python 3.10+ or use 'nix develop'."; \
	  exit 1; \
	}

_check-java-home:
	@test -n "$(SBT_JAVA_HOME)" || { \
	  echo "ERROR: JAVA_HOME is empty; cannot pin JDK for sbt"; \
	  exit 2; \
	}
#
# --- Python venv setup --------------------------------------------------------
ifeq ($(CI_SKIP_ML),1)
$(VENV):
	@echo ">> [venv] skipped (CI_SKIP_ML=1)"
else
$(VENV):
	@command -v $(PY) >/dev/null || { \
	  echo "ERROR: $(PY) not found. Install Python 3.10+ or use 'nix develop'."; \
	  exit 1; \
	}
	@echo "🌱 [venv] creating project venv at $(VENV)"
	@echo "   base python: $$($(PY) -c 'import sys; print(sys.executable)')"
	@$(PY) -m venv $(VENV)
	@echo "   upgrading pip (PIP_QUIET=$(PIP_QUIET))"
	@$(PIP) install $(PIP_QUIET) --upgrade pip
	@echo "   installing torch (TORCH_MODE=$(TORCH_MODE))"
	@$(TORCH_INSTALL)
	@if [ -f "$(REQS_FILE)" ]; then \
	  echo "   installing extra deps from $(REQS_FILE)"; \
	  $(PIP) install $(PIP_QUIET) -r "$(REQS_FILE)"; \
	else \
	  echo "⚠️  requirements file '$(REQS_FILE)' not found; skipping."; \
	fi
	@echo "✅ venv ready: $(VENV)"
endif
#
# --- Spark check -------------------------------------------------------------
_check-spark:
	@command -v $(SPARK_SUBMIT) >/dev/null || { echo "ERROR: spark-submit not found. Install Spark or use 'nix develop'."; exit 1; }

# --- Makefile Hygiene --------------------------------------------------------
# Probe all PROBE targets: try all declared targets, keep going, write a
# summary. Usage: make probe-all PROBE_JOBS=1 (or higher, but start at 1)
PROBE_JOBS ?= 1
PROBE_TARGETS := env diag _ensure-dirs _check-sbt _check-python _check-spark \
                 extract-lib-nix extract-lib-smoke extract-lib-smoke-nix \
                 build-agda-json show-agda-json-bin backend-test backend-smoke backend-clean \
                 extract-algebras-backend extract-algebras agda-algebras-metadata metadata extract-lib \
                 check check-nix audit audit-nix test test-strux-driver \
                 extract extract-stdlib extract-categories transform a2t etl \
                 filter bench \
                 dataset-stats dataset-stats-sample premise-eval-quick-sample premise-eval premise-eval-quick \
                 smoke smoke-nix gen-sample smoke-sample test-ml-pipeline test-agda-dojang test-all test-integration \
                 extract-algebras-legacy
probe-all:
	@mkdir -p "$(LOG_DIR)"
	@echo "→ probe-all: attempting (almost) all targets; logs in $(LOG_DIR)"
	@set +e; \
	fail=0; \
	for t in $(PROBE_TARGETS); do \
	  echo "------------------------------------------------------------"; \
	  echo ">>> make $$t"; \
	  log="$(LOG_DIR)/probe.$$t.log"; \
	  $(MAKE) --no-print-directory $$t >"$$log" 2>&1; \
	  rc="$$?"; \
	  if [ "$$rc" -ne 0 ]; then \
	    echo "✖ $$t (rc=$$rc)"; \
	    tail -n 30 "$$log" || true; \
	    fail=1; \
	  else \
	    echo "✓ $$t"; \
	  fi; \
	done; \
	exit "$$fail"

test-doc-howtorun:
	@echo "→ testing documented commands from docs/HowToRun.md"
	python3 scripts/python/doc_check.py docs/HowToRun.md --run -v

# -------------------------------------------------------------------------------
# 1.2.1. Project plan (docs/GITHUB_PROJECT.md <-> GitHub)
#
# The roadmap engine lives in the williamdemeo/github-project repository and is
# NOT vendored here (issue #92): it arrives as a flake input, pinned in
# flake.lock, and these targets run it through the ghproject-* apps this
# flake re-exports — upgrade deliberately with
# `nix flake update github-project`.  update/update-check talk to GitHub
# through an authenticated `gh`; lint is offline.
#
# Escape hatch for engine development or Nix-less machines: set
# GHPROJECT_DIR to a github-project checkout and the targets call its
# scripts with plain python3 (the engine is stdlib-only).
GHPROJECT_DIR ?=

ifneq (,$(GHPROJECT_DIR))
GHPROJECT_LINT         := python3 "$(GHPROJECT_DIR)/scripts/gh_project_lint.py"
GHPROJECT_UPDATE       := python3 "$(GHPROJECT_DIR)/scripts/gh_project_update.py"
GHPROJECT_UPDATE_CHECK := python3 "$(GHPROJECT_DIR)/scripts/gh_project_update.py" --check
else
# (\# because an unescaped # starts a comment inside an assignment)
GHPROJECT_LINT         := nix run .\#ghproject-lint --
GHPROJECT_UPDATE       := nix run .\#ghproject-update --
GHPROJECT_UPDATE_CHECK := nix run .\#ghproject-update-check --
endif

_check-ghproject:
	@test -z "$(GHPROJECT_DIR)" || test -f "$(GHPROJECT_DIR)/scripts/gh_project_update.py" || { \
	  echo "error: github-project engine not found at $(GHPROJECT_DIR)"; \
	  echo "       clone williamdemeo/github-project there, or unset GHPROJECT_DIR"; \
	  echo "       to use the flake input"; \
	  exit 1; }

project-lint: _check-ghproject
	$(GHPROJECT_LINT) docs/GITHUB_PROJECT.md

project-update: _check-ghproject
	$(GHPROJECT_UPDATE) docs/GITHUB_PROJECT.md

project-update-check: _check-ghproject
	$(GHPROJECT_UPDATE_CHECK) docs/GITHUB_PROJECT.md

# -------------------------------------------------------------------------------
# 1.3. nix wrappers: convenience wrappers for running from outside Nix
#
extract-lib-nix:
	@$(NIX_ALL) '$(MAKE) extract-lib'
#
# Smoke variant: run only first N modules (fast validation)
SMOKE_N ?= 10
extract-lib-smoke: agda-algebras-metadata _ensure-dirs
	@mkdir -p "$(LIB_CORPUS_META_DIR)"
	@head -n "$(SMOKE_N)" "$(LIB_MODULES_FILE)" > "$(LIB_CORPUS_META_DIR)/smoke-modules.txt"
	@$(MAKE) extract-lib LIB_MODULES_FILE="$(LIB_CORPUS_META_DIR)/smoke-modules.txt" LIB_RESUME=0
#
extract-lib-smoke-nix:
	@$(NIX_ALL) '$(MAKE) extract-lib-smoke'
#
#
# -------------------------------------------------------------------------------
# + 1.4. backend build/test (`build-agda-json`, `backend-test`, `backend-smoke`)
# agda-strux (Haskell executable: agda-json)
#
# We intentionally run cabal via the flake backend shell to ensure:
#   - cabal/ghc are compatible with the pinned Agda library (2.9.0, the
#     library output of the `agda` input itself)
#   - we don't accidentally pick up a random system cabal
# Backend test output retention
#
# By default we KEEP backend test output (JSONL + fixture copies) so it is easy
# to inspect/share; this can be disabled by setting BACKEND_TEST_KEEP=0.
# ------------------------------------------------------------------------------
BACKEND_TEST_KEEP ?= 1
BACKEND_TEST_OUT_ROOT ?= $(DATA)/test-output/agda-strux

build-agda-json:
	@$(call run_backend,cd "$(AGDA_STRUX_DIR)" && cabal build exe:agda-json)

show-agda-json-bin: build-agda-json
	@$(call run_backend,cd "$(AGDA_STRUX_DIR)" && cabal list-bin exe:agda-json)

backend-test:
	@echo ">> [backend-test] cabal test in $(AGDA_STRUX_DIR)"
	@$(call run_backend,cd "$(AGDA_STRUX_DIR)" && \
	  AGDA_JSON_TEST_KEEP="$(BACKEND_TEST_KEEP)" \
	  AGDA_JSON_TEST_OUT_ROOT="$(BACKEND_TEST_OUT_ROOT)" \
	  cabal test)

backend-test-clean:
	@echo ">> [backend-test-clean] removing $(BACKEND_TEST_OUT_ROOT)"
	@rm -rf "$(BACKEND_TEST_OUT_ROOT)"

backend-smoke:
	@echo ">> [backend-smoke] run agda-json on backend smoke target"
	@$(call run_backend,cd "$(AGDA_STRUX_DIR)" && $(MAKE) smoke)

backend-clean:
	@echo ">> [backend-clean] clean backend build artifacts (cabal)"
	@$(call run_backend,cd "$(AGDA_STRUX_DIR)" && cabal clean)

# ------------------------------------------------------------------------------
# 1.4.1. agda-mcp (Haskell MCP server) — build / test / smoke / serve
#
# Like the agda-strux targets above, these run cabal inside the flake backend
# shell (GHC 9.12.2 + Agda 2.9.0) via run_backend, so `make agda-mcp-test` works
# from outside a Nix shell.  When already inside `nix develop .#backend` (or in
# CI, whose outer step is `nix develop`), pass BACKEND_USE_NIX=0 to avoid nesting.
#
# agda-mcp does NOT link Agda-as-a-library — it calls the `agda` binary as a
# subprocess — so the build is light.  The Nix shell is needed to build with the
# pinned GHC and, for `agda-mcp-test`, to put `agda` + the repo-root
# `agda/libraries` on PATH so the tier-2 integration tests run instead of
# skipping.  `cd`-ing into $(AGDA_MCP_DIR) first also sidesteps the ambiguous
# `exe:agda-mcp` target selector that cabal reports at the repo root.
#
# Paths below are relative to $(AGDA_MCP_DIR) (build/test/smoke run there);
# the serve target goes through scripts/run-server.sh, which cd's to the repo
# root, so its paths are repo-root-relative.
# ------------------------------------------------------------------------------
AGDA_MCP_CORPUS       ?= test/resources/corpus-fixture.jsonl
AGDA_MCP_SMOKE_INPUT  ?= test/resources/mcp-smoke-input.jsonl
AGDA_MCP_SERVE_FLAGS  ?= -i agda-dojang/agda --library-file=agda/libraries -l agda-dojang -l standard-library
AGDA_MCP_SERVE_CORPUS ?= agda-mcp/test/resources/corpus-fixture.jsonl
# Per-agda-call bound, matching .mcp.json so this target really is the same
# invocation.  Sized for a *cold* first check, which builds .agdai interfaces for
# the whole import graph and can take minutes on a large library (issue #77).
AGDA_MCP_SERVE_TIMEOUT ?= 600

agda-mcp-build:
	@echo ">> [agda-mcp-build] cabal build in $(AGDA_MCP_DIR)"
	@$(call run_backend,cd "$(AGDA_MCP_DIR)" && cabal build exe:agda-mcp)

agda-mcp-test:
	@echo ">> [agda-mcp-test] cabal test in $(AGDA_MCP_DIR) — unit + corpus + Agda integration"
	@$(call run_backend,cd "$(AGDA_MCP_DIR)" && cabal test)

# Fast end-to-end sanity: build the server, then drive the real binary with a
# canned JSON-RPC sequence (initialize + tools/list) and assert it answers and
# presents the thirteen tools of the default surface, one name per tool
# family: proof-state, the project gate, the #75 live queries, and search,
# with search_by_name's inScopeAt (#203), which asks the #17 scope-aware
# question there; search_in_scope itself is presented only when --expose
# names it.  Complements agda-mcp-test,
# which exercises the tool handlers directly but not the server's stdio
# JSON-RPC loop.  No Agda needed.
agda-mcp-smoke:
	@echo ">> [agda-mcp-smoke] JSON-RPC round-trip through the agda-mcp server binary"
	@$(call run_backend,cd "$(AGDA_MCP_DIR)" && cabal build -v0 exe:agda-mcp && \
	  BIN=$$(cabal list-bin exe:agda-mcp) && \
	  OUT=$$("$$BIN" --corpus "$(AGDA_MCP_CORPUS)" < "$(AGDA_MCP_SMOKE_INPUT)" || true) && \
	  if echo "$$OUT" | grep -q serverInfo && echo "$$OUT" | grep -q get_goal && echo "$$OUT" | grep -q check_project && echo "$$OUT" | grep -q resolve_name && echo "$$OUT" | grep -q search_by_name && echo "$$OUT" | grep -q inScopeAt; then \
	    echo "agda-mcp-smoke: OK: server responds and presents core + project + live-query + search tools and inScopeAt"; \
	  else \
	    echo "agda-mcp-smoke: FAILED — server did not answer as expected; see its stderr above. stdout was:"; \
	    echo "$$OUT"; \
	    exit 1; \
	  fi)

# The launcher's own smoke (issue #242): scripts/run-server.sh started from a
# scratch client checkout with --cwd as a literal ${PWD}, as ${PWD:-...},
# absent, explicit from elsewhere, and as another variable; check_project must
# run the client's own gate in the first four, and the last must be refused.
# Issue #249 adds the fast path (AGDA_MCP_BIN and --agda-bin: the same gate,
# without the shell) and an AGDA_MCP_BIN naming a directory, refused on both
# paths before the shell.
# The launcher enters the backend shell itself, so only the build goes through
# run_backend, and the script needs nix on PATH even under BACKEND_USE_NIX=0
# (CI runs it from inside the shell, where the runner's nix is still on PATH).
agda-mcp-launcher-smoke:
	@echo ">> [agda-mcp-launcher-smoke] scripts/run-server.sh anchors the server where the client started it"
	@$(call run_backend,cd "$(AGDA_MCP_DIR)" && cabal build -v0 exe:agda-mcp)
	@./scripts/run-server-smoke.sh

# Launch to ready (issue #249): the wall time from starting a server command to
# its answer to initialize (scripts/python/launch_to_ready.py defines it), with
# the arguments of claude-tooling's agda-algebras registration, from an
# agda-algebras checkout, LAUNCH_TIME_RUNS times each way: `shell`, the
# launcher with AGDA_MCP_BIN unset (as every registration runs it today);
# `fast`, the launcher with AGDA_MCP_BIN naming the build (the fast path); and
# `direct`, the binary itself, the floor neither launcher can beat.  The shell
# row depends on whether this checkout's tracked files are modified (a dirty
# tree makes nix develop evaluate the flake again), so the target says which.
# LAUNCH_TIME_CORPUS= (empty) drops --corpus, whose load the server finishes
# before it answers.  The Agda, the registry, and the corpus default to the
# registration's: the agda-algebras checkout's own .agda/bin/agda and
# .agda/libraries, and agda-algebras corpus v0.2 (v0.1 before issue #393),
# read here from this checkout's data/ (the registration names main's).
# Run it outside nix develop, as a client would start it.
LAUNCH_TIME_RUNS      ?= 5
LAUNCH_TIME_FROM      ?= $(AGDA_ALGEBRAS_ROOT)
LAUNCH_TIME_BIN       ?= $(shell ls -t "$(AGDA_MCP_DIR)"/dist-newstyle/build/*/ghc-*/agda-mcp-*/x/agda-mcp/build/agda-mcp/agda-mcp 2>/dev/null | head -1)
LAUNCH_TIME_AGDA      ?= $(LAUNCH_TIME_FROM)/.agda/bin/agda
LAUNCH_TIME_LIBRARIES ?= $(LAUNCH_TIME_FROM)/.agda/libraries
LAUNCH_TIME_CORPUS    ?= $(PROJECT_ROOT)/data/corpora/agda-algebras/v0.2/corpus.jsonl
# The registration's arguments after its --cwd, which the launcher rows pass
# as the literal ${PWD} (the launcher substitutes it) and the direct row as
# the directory itself (the server refuses an unexpanded variable).
LAUNCH_TIME_ARGS       = --agda-bin "$(LAUNCH_TIME_AGDA)" \
  --agda-flags "--library-file=$(LAUNCH_TIME_LIBRARIES) -i $(PROJECT_ROOT)/agda-dojang/agda" \
  $(if $(LAUNCH_TIME_CORPUS),--corpus "$(LAUNCH_TIME_CORPUS)",) --timeout 600 \
  --check-command "make check AGDA=$(LAUNCH_TIME_AGDA)" --check-timeout 3600
LAUNCH_TIME_DRIVER     = $(CORPUS_PY) scripts/python/launch_to_ready.py --runs $(LAUNCH_TIME_RUNS) --from "$(LAUNCH_TIME_FROM)"
LAUNCH_TIME_LAUNCHER   = "$(PROJECT_ROOT)/scripts/run-server.sh" '--cwd' '$${PWD}' $(LAUNCH_TIME_ARGS)

agda-mcp-launch-time:
	@test -x "$(LAUNCH_TIME_BIN)" || { echo "ERROR: build the server first (make agda-mcp-build), or set LAUNCH_TIME_BIN"; exit 1; }
	@test -z "$(LAUNCH_TIME_CORPUS)" || test -f "$(LAUNCH_TIME_CORPUS)" || { echo "ERROR: no corpus at $(LAUNCH_TIME_CORPUS); set LAUNCH_TIME_CORPUS to one, or to nothing"; exit 1; }
	@echo ">> [agda-mcp-launch-time] $(LAUNCH_TIME_RUNS) runs each, from $(LAUNCH_TIME_FROM); corpus: $(or $(LAUNCH_TIME_CORPUS),(none))"
	@echo ">> [agda-mcp-launch-time] tracked files modified in this checkout: $$(git status --porcelain --untracked-files=no | wc -l)"
	@rows="$$(mktemp)" && \
	  $(LAUNCH_TIME_DRIVER) --label shell --unset AGDA_MCP_BIN -- $(LAUNCH_TIME_LAUNCHER) >> "$$rows" && \
	  $(LAUNCH_TIME_DRIVER) --label fast --env AGDA_MCP_BIN="$(LAUNCH_TIME_BIN)" -- $(LAUNCH_TIME_LAUNCHER) >> "$$rows" && \
	  $(LAUNCH_TIME_DRIVER) --label direct -- "$(LAUNCH_TIME_BIN)" --cwd "$(LAUNCH_TIME_FROM)" $(LAUNCH_TIME_ARGS) >> "$$rows"; \
	  status=$$?; \
	  echo "| Path | Runs | Min (s) | Median (s) | Max (s) |"; \
	  echo "|------|-----:|--------:|-----------:|--------:|"; \
	  cat "$$rows"; rm -f "$$rows"; exit $$status

# Launch the server for manual/interactive use (Ctrl-C to stop).  Goes through
# scripts/run-server.sh (the same launcher wired into .mcp.json), which enters
# the backend shell itself — so this target does NOT use run_backend.
agda-mcp-serve:
	@echo ">> [agda-mcp-serve] launching agda-mcp via scripts/run-server.sh (Ctrl-C to stop)"
	@./scripts/run-server.sh --agda-flags "$(AGDA_MCP_SERVE_FLAGS)" --corpus "$(AGDA_MCP_SERVE_CORPUS)" --timeout "$(AGDA_MCP_SERVE_TIMEOUT)"

agda-mcp-clean:
	@echo ">> [agda-mcp-clean] clean agda-mcp build artifacts (cabal)"
	@$(call run_backend,cd "$(AGDA_MCP_DIR)" && cabal clean)

# The issue-#163 measurement harness: replay every candidate this repository
# commits (the archived agent-bench fill_hole probes and the benchmark golds)
# through the batch fill_hole handler AND the interaction lane's Cmd_give, and
# write one row per candidate with both answers.  Not a server target, not run
# by CI, and it changes nothing: fill_hole restores the file it patched, and
# the lane reloads after every give that consumed a hole.
#
# Takes a few minutes: the batch side is a cold agda per candidate (about 5 s
# on the agda-algebras tier).  Override LANE_PARITY_CASES to replay a JSON case
# list instead of the built-in one (parity/probe-cases.json reproduces the
# issue's probe table; parity/deliberate-cases.json is the constructed set),
# and LANE_PARITY_FLAGS to change the flag set both lanes run with.
LANE_PARITY_OUT   ?= $(PROJECT_ROOT)/reports/lane-give-parity/parity-rows.jsonl
LANE_PARITY_FLAGS ?= -i agda-dojang/agda --library-file=agda/libraries -l agda-dojang -l standard-library -l agda-algebras
LANE_PARITY_CASES ?=

lane-give-parity:
	@echo ">> [lane-give-parity] replay committed candidates through both lanes (issue #163)"
	@mkdir -p "$$(dirname "$(LANE_PARITY_OUT)")"
	@$(call run_backend,cd "$(AGDA_MCP_DIR)" && cabal build -v0 exe:lane-give-parity && \
	  BIN=$$(cabal list-bin exe:lane-give-parity) && \
	  "$$BIN" --root "$(PROJECT_ROOT)" --agda-flags "$(LANE_PARITY_FLAGS)" \
	    $(if $(LANE_PARITY_CASES),--cases "$(LANE_PARITY_CASES)",) \
	    --out "$(LANE_PARITY_OUT)")

# The proof-search floor (issue #205): Agda's own proof search (Mimer, through
# agda-mcp's auto tool, started with --auto) at every benchmark obligation's
# hole, each term it finds judged by fill_hole under --safe, with no model and
# no ranking.  Writes rows.jsonl and summary.json under
# reports/auto-floor/<run-id>/.  Run inside nix develop .#backend with the
# server built (make agda-mcp-build); fill_hole patches each obligation in
# place and restores it, so run nothing else against the fixtures meanwhile.
# AUTO_FLOOR_ARGS takes the script's own options: --tiers or --ids to narrow
# the run, --hints needles to pass each row's needle: tags (the ones Agda types
# at the hole) as hints, --timeout-ms for the search's bound.
AUTO_FLOOR_BIN    ?= $(shell cd "$(AGDA_MCP_DIR)" && cabal list-bin exe:agda-mcp 2>/dev/null)
AUTO_FLOOR_RUN_ID ?= floor-$(shell date -u +%Y%m%d)
AUTO_FLOOR_ARGS   ?=

auto-floor:
	@test -x "$(AUTO_FLOOR_BIN)" || { echo "ERROR: build the server first (make agda-mcp-build), or set AUTO_FLOOR_BIN"; exit 1; }
	@echo ">> [auto-floor] $(AUTO_FLOOR_BIN) -> reports/auto-floor/$(AUTO_FLOOR_RUN_ID) $(AUTO_FLOOR_ARGS)"
	@$(CORPUS_PY) scripts/python/auto_floor.py --server "$(AUTO_FLOOR_BIN)" \
	  --run-id "$(AUTO_FLOOR_RUN_ID)" $(AUTO_FLOOR_ARGS)
#
#
# -------------------------------------------------------------------------------
# + 1.5. strux-driver tests
#
# Overridable driver knob (override with `make extract-algebras RESUME=0`)
RESUME ?= 1   # 1 => resume (default), 0 => --no-resume
#
# Scala driver (strux-driver) that calls agda-json backend and writes JSONL
extract-algebras-backend: _ensure-dirs _check-sbt _check-java-home build-agda-json
	@echo "[info] $$(date -u +%Y-%m-%dT%H:%M:%SZ) - [make extract-algebras-backend] AgdaJsonlDriver"
	@echo "[info] $$(date -u +%Y-%m-%dT%H:%M:%SZ) - [make extract-algebras-backend]   project-root : $(PROJECT_ROOT)"
	@echo "[info] $$(date -u +%Y-%m-%dT%H:%M:%SZ) - [make extract-algebras-backend]  agda-lib-dir : $(AGDA_LIB_DIR)"
	@echo "[info] $$(date -u +%Y-%m-%dT%H:%M:%SZ) - [make extract-algebras-backend]  src-dir      : $(AGDA_ALGEBRAS_SRC)"
	@echo "[info] $$(date -u +%Y-%m-%dT%H:%M:%SZ) - [make extract-algebras-backend]  modules-file : $(AGDA_ALGEBRAS_MODULES_FILE)"
	@echo "[info] $$(date -u +%Y-%m-%dT%H:%M:%SZ) - [make extract-algebras-backend]  out-dir      : $(DATA_ALGEBRAS_RAW)"
	@echo "[info] $$(date -u +%Y-%m-%dT%H:%M:%SZ) - [make extract-algebras-backend]  parallelism  : $(PAR)"
	@mkdir -p "$(DATA_ALGEBRAS_RAW)/jsonl" "$(DATA_ALGEBRAS_RAW)/logs"
	@$(RESOLVE_AGDA_JSON_BIN); \
	"$(SBT_RUNNER)" \
	  --agda-json-bin "$$AGDA_JSON_BIN" \
	  --project-dir "$(STRUX_DRIVER_DIR)" \
	  --java-home   "$(SBT_JAVA_HOME)" \
	  --sbt         "$(SBT)" \
	  --sbt-flags   "$(SBT_FLAGS)" \
	  --jmo         "$(JMO)" \
	  -- \
	  "project StruxDriver" \
	  "runMain struxdriver.extract.AgdaJsonlDriver $(AGDA_JSONL_ARGS_BASE) $(AGDA_JSONL_ARGS)"

# alias: "extract-algebras" means backend by default
extract-algebras: extract-algebras-backend
#
#
# -------------------------------------------------------------------------------
# + 1.6. `extract-lib` + `extract-lib-smoke` (our current extraction path)
#
# ---- Generate metadata for agda-algebras library ----
#
# agda-algebras generates its two aggregator modules, src/Everything.agda and
# src/EverythingLegacy.agda, with its own Makefile and gitignores them, so a
# checkout keeps whatever copies its last `make` wrote.  The metadata script
# imports every module file under src/, those two included, and type-checks the
# lot, so a stale copy breaks the scan: in 2026-10, copies written before the
# library switched every module to --without-K (agda-algebras 25f8934ae) still
# said --cubical-compatible and failed with CoInfectiveImport.  So the recipe
# regenerates them first, with the library's own rule (find and sed, no Agda),
# whenever the checkout has a rule that would run; `make -q` asks the
# checkout's Makefile without running anything, and exits 1 only when a recipe
# would run (0 when nothing would, as for an existing file with no rule; 2 when
# there is no rule and no file).  A dry run (`make -n`) cannot tell those
# apart: it exits 0 for an existing file with no rule.  (The script writes its
# own root module into the checkout, so the checkout is writable whenever the
# step can succeed at all.)
# Neither aggregator declares anything, so neither adds a corpus row.
AGDA_ALGEBRAS_AGGREGATORS := Everything.agda EverythingLegacy.agda
agda-algebras-metadata:
	@if [ -z "$(AGDA_ALGEBRAS_ROOT)" ]; then \
	  echo "[info] $$(date -u +%Y-%m-%dT%H:%M:%SZ) - [make agda-algebras-metadata] ❌ ERROR: AGDA_ALGEBRAS_ROOT is not set."; \
	  echo "[info] $$(date -u +%Y-%m-%dT%H:%M:%SZ) - [make agda-algebras-metadata]           Set it in the Makefile or on the command line, e.g."; \
	  echo "[info] $$(date -u +%Y-%m-%dT%H:%M:%SZ) - [make agda-algebras-metadata]           make agda-algebras-metadata AGDA_ALGEBRAS_ROOT=/path/to/agda-algebras"; \
	  exit 1; \
	fi
	@$(MAKE) -s -q -C "$(AGDA_ALGEBRAS_ROOT)" $(AGDA_ALGEBRAS_AGGREGATORS) >/dev/null 2>&1; \
	if [ $$? -eq 1 ]; then \
	  echo "[info] $$(date -u +%Y-%m-%dT%H:%M:%SZ)  [agda-algebras-metadata]  - regenerating $(AGDA_ALGEBRAS_AGGREGATORS) in $(AGDA_ALGEBRAS_ROOT)"; \
	  $(MAKE) --no-print-directory -C "$(AGDA_ALGEBRAS_ROOT)" $(AGDA_ALGEBRAS_AGGREGATORS) || exit 1; \
	else \
	  echo "[info] $$(date -u +%Y-%m-%dT%H:%M:%SZ)  [agda-algebras-metadata]  - not regenerating $(AGDA_ALGEBRAS_AGGREGATORS): $(AGDA_ALGEBRAS_ROOT) has no rule that would rewrite them"; \
	fi
	@echo "[info] $$(date -u +%Y-%m-%dT%H:%M:%SZ)  [agda-algebras-metadata]  - running $(AGDA_LIB_METADATA_SCRIPT)"
	python3 $(AGDA_LIB_METADATA_SCRIPT) "$(AGDA_ALGEBRAS_ROOT)" \
	  --lib-name agda-algebras \
	  --out-dir $(AGDA_LIB_METADATA_OUT) \
	  $(AGDA_LIBRARIES_FILE_ARG) \
	  --format txt
#
metadata: agda-algebras-metadata # alias
#
# Main target: agda-json backend build
# assumes tools available, but will still build backend via nix
# The metadata prerequisite is substitutable: the agda-algebras lane scans its
# checkout for the module list and DOT graph, while a lane that supplies its
# own LIB_MODULES_FILE (corpus-stdlib) passes EXTRACT_LIB_METADATA_DEP= to
# skip a scan of the wrong library.
EXTRACT_LIB_METADATA_DEP ?= agda-algebras-metadata
extract-lib: _ensure-dirs _check-sbt _check-spark build-agda-json $(EXTRACT_LIB_METADATA_DEP)
	@set -u -o pipefail; \
	mkdir -p "$(LIB_JSONL_DIR)" "$(LIB_LOG_DIR)" "$(LIB_MANIFEST_DIR)"; \
	TS="$$(date -u +%Y%m%dT%H%M%SZ)"; \
	MANIFEST="$(LIB_MANIFEST_DIR)/$$TS.json"; \
	echo "[info] $$(date -u +%Y-%m-%dT%H:%M:%SZ) - [make extract-lib] out-root     : $(LIB_OUT_ROOT)"; \
	echo "[info] $$(date -u +%Y-%m-%dT%H:%M:%SZ) - [make extract-lib] src-dir      : $(LIB_SRC_DIR)"; \
	echo "[info] $$(date -u +%Y-%m-%dT%H:%M:%SZ) - [make extract-lib] modules-file : $(LIB_MODULES_FILE)"; \
	echo "[info] $$(date -u +%Y-%m-%dT%H:%M:%SZ) - [make extract-lib] agda-lib-dir : $(AGDA_LIB_DIR)"; \
	$(RESOLVE_AGDA_JSON_BIN); \
	echo "[info] $$(date -u +%Y-%m-%dT%H:%M:%SZ) - [make extract-lib] agda-json    : $$AGDA_JSON_BIN"; \
	echo "[info] $$(date -u +%Y-%m-%dT%H:%M:%SZ) - [make extract-lib] manifest     : $$MANIFEST"; \
	test -n "$$AGDA_JSON_BIN"; \
	START="$$(date -u +%Y-%m-%dT%H:%M:%SZ)"; \
	GITREV="$$(git rev-parse HEAD 2>/dev/null || echo unknown)"; \
	AGDAVER="$$(agda --version 2>/dev/null | head -n1 || echo unknown)"; \
	JAVA17_HOME="$${JAVA_HOME:-}"; \
	if [ -z "$$JAVA17_HOME" ]; then \
	  echo "[info] $$(date -u +%Y-%m-%dT%H:%M:%SZ) - [make extract-lib] ERROR: JAVA_HOME is empty; cannot pin JDK for sbt"; \
	  exit 2; \
	fi; \
	echo "[info] $$(date -u +%Y-%m-%dT%H:%M:%SZ) - [make extract-lib] java -version before:"; java -version 2>&1 | head -n1 || true; \
	echo "[info] $$(date -u +%Y-%m-%dT%H:%M:%SZ) - [make extract-lib] arg --agda-json: $$AGDA_JSON_BIN"; \
	\
	$(SBT_RUNNER) \
	  --agda-json-bin "$$AGDA_JSON_BIN" \
	  --project-dir "$(STRUX_DRIVER_DIR)" \
	  --java-home   "$(SBT_JAVA_HOME)" \
	  --sbt         "$(SBT)" \
	  --sbt-flags   "$(SBT_FLAGS)" \
	  --jmo         "$(JMO)" \
	  -- \
	  "project StruxDriver" \
	  "runMain struxdriver.extract.AgdaJsonlDriver $(AGDA_JSONL_ARGS_BASE) $(AGDA_JSONL_ARGS)"; \
	EXIT_CODE="$$?" ; \
	set -e; \
	JSONL_FILES="$$(find "$(LIB_RAW_ROOT)" -type f -name '*.jsonl' 2>/dev/null | wc -l | tr -d ' ')"; \
	if [ "$$EXIT_CODE" -eq 0 ] && [ "$$JSONL_FILES" -eq 0 ]; then \
	  echo "[info] $$(date -u +%Y-%m-%dT%H:%M:%SZ) - [make extract-lib] ERROR: AgdaJsonlDriver exited 0 but produced no JSONL files"; \
	  EXIT_CODE=2; \
	fi; \
	\
	END="$$(date -u +%Y-%m-%dT%H:%M:%SZ)"; \
	printf '{\n'                                      > "$$MANIFEST"; \
	printf '  "lib": "%s",\n'        "$(LIB_NAME)"     >> "$$MANIFEST"; \
	printf '  "start": "%s",\n'      "$$START"         >> "$$MANIFEST"; \
	printf '  "end": "%s",\n'        "$$END"           >> "$$MANIFEST"; \
	printf '  "exit_code": %s,\n'    "$$EXIT_CODE"     >> "$$MANIFEST"; \
	printf '  "git_rev": "%s",\n'    "$$GITREV"        >> "$$MANIFEST"; \
	printf '  "agda": "%s",\n'       "$$AGDAVER"        >> "$$MANIFEST"; \
	printf '  "modules_file": "%s",\n' "$(LIB_MODULES_FILE)" >> "$$MANIFEST"; \
	printf '  "jsonl_files": %s\n'   "$$JSONL_FILES"   >> "$$MANIFEST"; \
	printf '}\n'                                     >> "$$MANIFEST"; \
	echo "[info] $$(date -u +%Y-%m-%dT%H:%M:%SZ) - [make extract-lib]  ✅ wrote $$MANIFEST"; \
	\
	if [ "$$EXIT_CODE" -ne 0 ]; then \
	  echo "[info] $$(date -u +%Y-%m-%dT%H:%M:%SZ) - [make extract-lib] ❌ FAIL (exit $$EXIT_CODE)"; \
	  exit "$$EXIT_CODE"; \
	fi
#
#
# -------------------------------------------------------------------------------
# + 1.6.1. Corpus packaging (issue #84)
#
# `extract-lib` leaves a per-module JSONL tree under $(LIB_RAW_ROOT); these
# targets turn it into the four artifacts a published corpus needs:
#
#   +  corpus.jsonl / corpus.jsonl.gz — every row, concatenated deterministically
#   +  coverage.json                  — modules attempted, succeeded, failed, why
#   +  provenance.json                — library commit, toolchain pins, digests
#   +  stats.json / stats.md          — the statistics a dataset card quotes
#
# Everything lands under $(CORPUS_OUT_DIR), which is gitignored: a 200 MB
# corpus is a release asset, not a repository file.  The dataset card that
# describes it IS committed, at $(CORPUS_CARD).
#
# `corpus` works outside a Nix shell (the Agda version then records as
# "unknown"); `corpus-nix` runs it in .#backend so the provenance record can
# ask the pinned `agda` its version.
CORPUS_VERSION      ?= v0.2
CORPUS_OUT_DIR      ?= $(DATA)/corpora/$(LIB_NAME)/$(CORPUS_VERSION)
CORPUS_JSONL        ?= $(CORPUS_OUT_DIR)/corpus.jsonl
CORPUS_CARD         ?= $(PROJECT_ROOT)/docs/corpora/$(LIB_NAME)-$(CORPUS_VERSION).md
CORPUS_DEP_GRAPH    ?= $(LIB_CORPUS_META_DIR)/dependency-graph.dot
CORPUS_ASSEMBLE     := $(PROJECT_ROOT)/scripts/python/corpus/assemble.py
CORPUS_STATS        := $(PROJECT_ROOT)/scripts/python/corpus/stats.py
# The scripts import scripts.python.utils, so the repo root must be importable.
CORPUS_PY            = PYTHONPATH="$(PROJECT_ROOT)" $(PY)

# Sequenced through recursive make rather than declared as two prerequisites:
# prerequisites are independent to make, so `make -j corpus` could run the stats
# over a corpus.jsonl that assembly was still writing.  Both halves stay
# independently callable.
corpus:
	@$(MAKE) --no-print-directory corpus-assemble
	@$(MAKE) --no-print-directory corpus-stats

corpus-nix:
	@$(NIX_BACKEND) '$(MAKE) corpus'

corpus-assemble:
	@echo ">> [corpus-assemble] $(LIB_NAME) $(CORPUS_VERSION) -> $(CORPUS_OUT_DIR)"
	@$(CORPUS_PY) $(CORPUS_ASSEMBLE) \
	  --jsonl-dir "$(LIB_JSONL_DIR)" \
	  --run-manifest "$(LIB_RAW_ROOT)/run-manifest.json" \
	  --modules-file "$(LIB_MODULES_FILE)" \
	  --out-dir "$(CORPUS_OUT_DIR)" \
	  --library "$(LIB_NAME)" \
	  --library-root "$(AGDA_ALGEBRAS_ROOT)" \
	  --repo-root "$(PROJECT_ROOT)" \
	  --flake-lock "$(PROJECT_ROOT)/flake.lock" \
	  --agda-libraries-file "$(AGDA_LIBRARIES_FILE)" \
	  --gzip

corpus-stats:
	@echo ">> [corpus-stats] $(CORPUS_JSONL) -> $(CORPUS_OUT_DIR)/stats.{json,md}"
	@$(CORPUS_PY) $(CORPUS_STATS) \
	  --corpus "$(CORPUS_JSONL)" \
	  --out-dir "$(CORPUS_OUT_DIR)" \
	  --library "$(LIB_NAME)" \
	  --dependency-graph "$(CORPUS_DEP_GRAPH)"

# -----------------------------------------------------------------------------
# The stdlib corpus lane (issue #123): extract the pinned Nix-store stdlib —
# read-only, with its prebuilt interfaces, so the whole 1153-module run is
# minutes — then package it with coverage, provenance, and stats.  The store
# path is discovered from the shellHook-written libraries file, so the corpus
# is pinned to the SAME stdlib the benchmark toolchain resolves; the module
# list is generated here (find over src/), so the agda-algebras metadata
# prerequisite is skipped, and the dependency DOT comes from
# scripts/corpus-stdlib-depgraph.sh (see its header for why the algebras
# scanner cannot do it).  RESUME=0 is the default: a publishable corpus wants
# the from-scratch run the extraction skill calls for.
corpus-stdlib: _ensure-dirs
	@set -e; \
	STDLIB_LIB=$$(grep -o '/nix/store/[^ ]*standard-library[^ ]*\.agda-lib' "$(AGDA_LIB_DIR)/libraries" | head -1); \
	test -n "$$STDLIB_LIB" || { echo "ERROR: no store stdlib in $(AGDA_LIB_DIR)/libraries; enter nix develop once to write it"; exit 1; }; \
	STDLIB_ROOT=$$(dirname "$$STDLIB_LIB"); \
	META="$(DATA)/corpora-metadata/agda-stdlib"; mkdir -p "$$META"; \
	( cd "$$STDLIB_ROOT/src" && find . -name '*.agda' | sed 's|^\./||; s|\.agda$$||; s|/|.|g' | sort ) > "$$META/all-modules.txt"; \
	echo ">> [corpus-stdlib] $$(wc -l < "$$META/all-modules.txt") modules from $$STDLIB_ROOT/src"; \
	$(MAKE) extract-lib LIB_NAME=agda-stdlib LIB_SRC_DIR="$$STDLIB_ROOT/src" \
	  LIB_MODULES_FILE="$$META/all-modules.txt" EXTRACT_LIB_METADATA_DEP= RESUME=$(STDLIB_CORPUS_RESUME); \
	"$(PROJECT_ROOT)/scripts/corpus-stdlib-depgraph.sh" \
	  "$(DATA)/agda-stdlib/raw/run-manifest.json" "$$META/dependency-graph.dot" "$(AGDA_LIB_DIR)/libraries"; \
	$(MAKE) corpus LIB_NAME=agda-stdlib AGDA_ALGEBRAS_ROOT="$$STDLIB_ROOT" \
	  LIB_MODULES_FILE="$$META/all-modules.txt"

STDLIB_CORPUS_RESUME ?= 0

corpus-stdlib-nix:
	@$(NIX_ALL) '$(MAKE) corpus-stdlib'

# Load the assembled corpus into agda-mcp and drive the three search tools over
# the real JSON-RPC transport.  Complements agda-mcp-smoke, which answers the
# same questions against the 24-row test fixture.
# The probe patterns default to agda-algebras names; another library's lane
# overrides them (the stdlib corpus: CORPUS_SMOKE_NAME_PATTERN=+-comm).
CORPUS_SMOKE_TYPE_PATTERN ?= Algebra
CORPUS_SMOKE_NAME_PATTERN ?= ∘-hom
corpus-mcp-smoke:
	@echo ">> [corpus-mcp-smoke] agda-mcp search tools against $(CORPUS_JSONL)"
	@$(call run_backend,"$(PROJECT_ROOT)/scripts/corpus-mcp-smoke.sh" --corpus "$(CORPUS_JSONL)" --type-pattern "$(CORPUS_SMOKE_TYPE_PATTERN)" --name-pattern "$(CORPUS_SMOKE_NAME_PATTERN)")

# The composition tier's miner (issue #160): chain the agda-algebras corpus by
# types into candidate statements whose proof strings several corpus lemmas
# together, check each against the whole corpus (no lemma states it, the
# loop's moves cannot prove it, every needle is necessary and nameable), and
# write the survivors, ranked, as JSONL.  The library source is the one the
# corpus was extracted from; by default the agda-algebras line of the registry
# the dev shell writes ($(AGDA_DIR)/libraries), with its `include: src`.
COMPOSITIONS_CORPUS      ?= data/corpora/agda-algebras/v0.2/corpus.jsonl
COMPOSITIONS_LIBRARY_SRC ?= $(patsubst %/agda-algebras.agda-lib,%/src,$(shell grep -s '/agda-algebras.agda-lib$$' "$(AGDA_DIR)/libraries" | head -1))
COMPOSITIONS_OUT         ?= data/benchmarks/reports/compositions/candidates.jsonl
COMPOSITIONS_ARGS        ?=

.PHONY: mine-compositions
mine-compositions:
	@test -n "$(COMPOSITIONS_LIBRARY_SRC)" || { echo "ERROR: set COMPOSITIONS_LIBRARY_SRC to agda-algebras' src/, or run inside nix develop .#backend"; exit 1; }
	@echo ">> [mine-compositions] $(COMPOSITIONS_CORPUS) (library source $(COMPOSITIONS_LIBRARY_SRC)) -> $(COMPOSITIONS_OUT)"
	@$(CORPUS_PY) scripts/python/corpus/mine_compositions.py --corpus "$(COMPOSITIONS_CORPUS)" \
	  --library-src "$(COMPOSITIONS_LIBRARY_SRC)" --out "$(COMPOSITIONS_OUT)" $(COMPOSITIONS_ARGS)

# ---- Python script suites (scripts/python/tests) ----
# pytest is not in the system python3; enter `nix develop .#mlPipeline` (or the
# project venv) for it.  Skipping rather than failing keeps `make test-all`
# usable on a machine without it.
test-scripts-python:
	@echo ">> [test-scripts-python] pytest in scripts/python/tests"
	@if $(CORPUS_PY) -c 'import pytest' >/dev/null 2>&1; then \
	  $(CORPUS_PY) -m pytest -q scripts/python/tests; \
	else \
	  echo "  pytest not available for $(PY); skipping (try: nix develop .#mlPipeline)"; \
	fi

# ---- Field reports (docs/field-reports, issue #252) ----
# Sessions in other repositories run scripts/python/field_report.py by
# absolute path (new, then submit; docs/field-reports/README.md), so these
# targets are only for work here: the index table, generated from the
# reports' headers, and the script's suite, which also checks every
# committed report.  The index runs on the system python3; the suite needs
# pytest (nix develop .#mlPipeline).
field-reports-index:
	@$(CORPUS_PY) scripts/python/field_report.py index --repo "$(PROJECT_ROOT)"

field-reports-test:
	@$(CORPUS_PY) -m pytest -q scripts/python/tests/test_field_report.py
#
#
# -------------------------------------------------------------------------------
# 1.7. Tests
#
# Use:
# + `make check` when already in the right shell
# + `make check-nix` when outside a Nix shell
check:
	@echo "→ check (fast): strux-driver tests + backend tests + backend smoke"
	@$(MAKE) --no-print-directory test-strux-driver
	@$(MAKE) --no-print-directory backend-test
	@$(MAKE) --no-print-directory backend-smoke
	@echo "✓ check OK"

check-nix:
	@echo "→ check-nix: run strux-driver checks in .#all, backend checks in .#backend"
	@$(NIX_ALL)     '$(MAKE) --no-print-directory test-strux-driver'
	@$(NIX_BACKEND) '$(MAKE) --no-print-directory backend-test'
	@$(NIX_BACKEND) '$(MAKE) --no-print-directory backend-smoke'
	@echo "✓ check-nix OK"

#
# Audit: full suite of reliable targets
# A curated list of targets that should always work.
AUDIT_TARGETS ?= diag test-strux-driver backend-test backend-smoke build-agda-json show-agda-json-bin extract-lib-smoke
#
audit:
	@echo "→ audit $(AUDIT_TARGETS)"
	@set -e; \
	for t in $(AUDIT_TARGETS); do \
	  echo "------------------------------------------------------------"; \
	  echo ">>> make $$t"; \
	  $(MAKE) --no-print-directory $$t; \
	done; \
	echo "✓ audit OK"
#
audit-nix:
	@echo "→ audit $(AUDIT_TARGETS)"
	@set -e; \
	for t in $(AUDIT_TARGETS); do \
	  echo "------------------------------------------------------------"; \
	  echo ">>> make $$t"; \
	  $(NIX_ALL) "$(MAKE) --no-print-directory $$t"; \
	done; \
	echo "✓ audit OK"
#
# ---- Run tests ----
# Keep `make test` as the canonical Scala test entrypoint
test: test-strux-driver
#
test-strux-driver: _check-sbt build-agda-json
	@echo ">> [test-strux-driver] sbt test in strux-driver/ (with AGDA_JSON_BIN if available)"
	@set -e; \
	$(RESOLVE_AGDA_JSON_BIN); \
	cd $(STRUX_DRIVER) && AGDA_JSON_BIN="$$AGDA_JSON_BIN" AGDA_DIR="$(AGDA_LIB_DIR)" $(SBT) test
#
# ==============================================================================




# ==============================================================================
# Section 2 — Pipeline / ML
# ==============================================================================
#
# 2.1. extract: call Scala main directly (AgdaExtractorMain)
# 2.2. transform: Scala Agda2TrainTransformer (reflection JSON → AgdaData JSONL)
# 2.3. a2t: legacy reducer (Agda2Train JSON → canonical AgdaData)
# 2.4. etl: Spark ETL (JSONL -> Parquet)
# 2.5. ETL corpora + Python tooling: agda-algebras ETL, filter, retrieval trainer
# 2.6. bench: AgdaDojang dojo (still delegated for now)
# 2.7. dataset-stats: Dataset utilities (Scala mains in strux-driver/)
# 2.8. smoke: Top-level smoke tests
# 2.9. Proof Completion: end-to-end smoke test for proof completion
# 2.10. Proof Benchmarks: proof completion benchmarks testing
#
# ------------------------------------------------------------------------------
# 2.1. AgdaExtractorMain
#    Input:  $(EXTRACT_INPUT)
#    Output: $(TRAIN_DATA)
extract: _ensure-dirs _check-sbt
	@if [ ! -e "$(EXTRACT_INPUT)" ]; then \
	  echo "ERROR: '$(EXTRACT_INPUT)' does not exist."; exit 1; fi
	@echo ">> [extract] $(EXTRACT_INPUT) -> $(TRAIN_DATA)"
	@mkdir -p $(dir $(TRAIN_DATA))
	cd $(STRUX_DRIVER) && \
	  $(SBT) $(SBT_FLAGS) "runMain struxdriver.extract.AgdaExtractorMain $(EXTRACT_INPUT) $(TRAIN_DATA)"
	@[ -s "$(TRAIN_DATA)" ] || { echo "❌ Expected $(TRAIN_DATA)."; exit 1; }
	@echo "✅ wrote $(TRAIN_DATA)"

# Library-specific extract targets (wrappers around `extract`)
extract-stdlib: _ensure-dirs _check-sbt
	@if [ ! -d "$(AGDA_STDLIB_SRC)" ]; then \
	  echo "ERROR: AGDA_STDLIB_SRC not found at '$(AGDA_STDLIB_SRC)'."; \
	  echo "       Override AGDA_STDLIB_ROOT=/path/to/agda-stdlib-2.2"; \
	  exit 1; \
	fi
	@$(MAKE) extract EXTRACT_INPUT="$(AGDA_STDLIB_SRC)" DATA_TRAIN="$(DATA_STDLIB)"

extract-categories: _ensure-dirs _check-sbt
	@if [ ! -d "$(AGDA_CATEGORIES_SRC)" ]; then \
	  echo "ERROR: AGDA_CATEGORIES_SRC not found at '$(AGDA_CATEGORIES_SRC)'."; \
	  echo "       Override AGDA_CATEGORIES_ROOT=/path/to/agda-categories"; \
	  exit 1; \
	fi
	@$(MAKE) extract EXTRACT_INPUT="$(AGDA_CATEGORIES_SRC)" DATA_TRAIN="$(DATA_CATEGORIES)"

# ------------------------------------------------------------------------------
# 2.2. Agda2TrainTransformer (reflection JSON → AgdaData JSONL)
transform: _check-sbt
	@if [ ! -e "$(A2T_JSON_INPUT)" ]; then \
	  echo "ERROR: '$(A2T_JSON_INPUT)' does not exist."; exit 1; fi
	@mkdir -p $(dir $(A2T_OUT))
	@echo ">> [transform] $(A2T_JSON_INPUT) -> $(A2T_OUT)"
	cd $(STRUX_DRIVER) && \
	  $(SBT) $(SBT_FLAGS) "runMain struxdriver.transform.Agda2TrainTransformer $(A2T_JSON_INPUT) $(A2T_OUT)"
	@[ -s "$(A2T_OUT)" ] || { echo "❌ Expected $(A2T_OUT)."; exit 1; }
	@echo "✅ wrote $(A2T_OUT)"

# ------------------------------------------------------------------------------
# 2.3. Agda2TrainReducer: legacy Agda2Train JSON → canonical AgdaData
a2t: _ensure-dirs _check-sbt
	@if [ ! -e "$(A2T_JSON_INPUT)" ]; then \
	  echo "ERROR: '$(A2T_JSON_INPUT)' does not exist."; exit 1; fi
	@echo ">> [a2t] $(A2T_JSON_INPUT) -> $(DATA_A2T_SIMPLE)"
	cd $(STRUX_DRIVER) && \
	  $(SBT) $(SBT_FLAGS) "runMain struxdriver.reduce.Agda2TrainReducer $(A2T_JSON_INPUT) $(DATA_A2T_SIMPLE)"
	@[ -s "$(DATA_A2T_SIMPLE)" ] || { echo "❌ Expected $(DATA_A2T_SIMPLE)."; exit 1; }
	@echo "✅ wrote $(DATA_A2T_SIMPLE)"

# ------------------------------------------------------------------------------
# 2.4. ProcessAgda (Spark ETL): JSONL -> Parquet
etl: _ensure-dirs _check-sbt
	@if [ ! -s "$(DATA_TRAIN)" ]; then \
	  echo "ERROR: '$(DATA_TRAIN)' not found. Run 'make extract' first."; \
	  exit 1; \
	fi
	@echo ">> [etl] Spark: JSONL -> Parquet -> $(TRAIN_PARQUET)"
	cd ml-pipeline && \
	  $(SBT) $(SBT_FLAGS) "project etl" "runMain etl.PreprocessAgda"
	@[ -s "$(TRAIN_PARQUET)" ] || { echo "❌ Expected $(TRAIN_PARQUET) to be written by ETL."; exit 1; }
	@echo "✅ wrote $(TRAIN_PARQUET)"

# ------------------------------------------------------------------------------
# 2.5. ETL
#
# Example usage:
#   # test run
#   make extract-lib
#   make train-jsonl-sample
#   cd ml-pipeline && sbt -batch "project etl" test
#   # real runs
#	make train-jsonl
#   cd ml-pipeline && sbt -batch "project etl" "runMain etl.PreprocessAgda ../../data/train.jsonl ../features"
#
# Where backend JSONL shards live (agda-json outputs)
RAW_JSONL_DIR ?= data/agda-algebras/raw/jsonl
#
# Outputs
TRAIN_JSONL      ?= data/train.jsonl
TRAIN_JSONL_SAMP ?= data/train.sample.jsonl
#
# ------------------------------------------------------------------------------
# 2.5.0  Corpus ETL: agda-algebras (config-driven contract)
CONFIG_AGDA_ALGEBRAS ?= $(PROJECT_ROOT)/configs/agda-algebras.yaml

# We follow Issue #19 convention (inside ml-pipeline/)
ALG_CORPUS_OUT_DIR   ?= $(ML_PIPE)/data/agda-algebras

# Temporary merged JSONL location (matches config contract; OK if it already exists)
ALG_MERGED_JSONL     ?= $(DATA)/agda-algebras/raw/jsonl/combined.jsonl

# Smoke controls for CI / quick dev
ALG_SMOKE_SHARDS ?= 3
ALG_SMOKE_LINES  ?= 2000

# Sample controls (tweak as needed)
SAMPLE_SHARDS ?= 5      # number of shard files (sorted) to include
SAMPLE_LINES  ?= 2000   # max lines in sample output
HEAD_LINES    ?= 20000  # max lines for "head of full"
#
train-jsonl: _ensure-dirs
	@echo ">> [train-jsonl] concatenate ALL backend shards -> $(TRAIN_JSONL)"
	@rm -f "$(TRAIN_JSONL)"
	@find "$(RAW_JSONL_DIR)" -name '*.jsonl' -type f -print0 \
	  | sort -z | xargs -0 cat >> "$(TRAIN_JSONL)"
	@[ -s "$(TRAIN_JSONL)" ] || { echo "❌ Expected non-empty $(TRAIN_JSONL)"; exit 1; }
	@echo "✅ wrote $(TRAIN_JSONL)"

# Deterministic, small subset for rapid ETL dev.
# Uses the first SAMPLE_SHARDS shard files (after sort), then caps to SAMPLE_LINES lines.
train-jsonl-sample: _ensure-dirs
	@echo ">> [train-jsonl-sample] $(SAMPLE_SHARDS) shards (sorted) -> $(TRAIN_JSONL_SAMP) (<= $(SAMPLE_LINES) lines)"
	@rm -f "$(TRAIN_JSONL_SAMP)"
	@find "$(RAW_JSONL_DIR)" -name '*.jsonl' -type f -print0 \
	  | sort -z | head -z -n $(strip $(SAMPLE_SHARDS)) | xargs -0 -r cat \
	  | head -n $(strip $(SAMPLE_LINES)) >> "$(TRAIN_JSONL_SAMP)"
	@[ -s "$(TRAIN_JSONL_SAMP)" ] || { echo "❌ Expected non-empty $(TRAIN_JSONL_SAMP)"; exit 1; }
	@echo "✅ wrote $(TRAIN_JSONL_SAMP)"
#
# Quick smoke: build full stream then take first HEAD_LINES lines.
train-jsonl-head: _ensure-dirs
	@echo ">> [train-jsonl-head] head $(HEAD_LINES) of full -> $(TRAIN_JSONL_SAMP)"
	@rm -f "$(TRAIN_JSONL_SAMP)"
	@find "$(RAW_JSONL_DIR)" -name '*.jsonl' -type f -print0 \
	  | sort -z | xargs -0 -r cat | head -n $(strip $(HEAD_LINES)) >> "$(TRAIN_JSONL_SAMP)"
	@[ -s "$(TRAIN_JSONL_SAMP)" ] || { echo "❌ Expected non-empty $(TRAIN_JSONL_SAMP)"; exit 1; }
	@echo "✅ wrote $(TRAIN_JSONL_SAMP)"

## ------------------------------------------------------------------------------
# 2.5.1. ETL for agda-algebras corpus (config-driven contract)
#
# Produces:
#   ml-pipeline/data/agda-algebras/train.parquet
#   ml-pipeline/data/agda-algebras/test.parquet
#
# Smoke mode:
#   make etl-agda-algebras-smoke
#
AGDA_ALGEBRAS_JSONL_DIR ?= $(DATA)/agda-algebras/raw/jsonl
AGDA_ALGEBRAS_COMBINED  ?= $(AGDA_ALGEBRAS_JSONL_DIR)/combined.jsonl
AGDA_ALGEBRAS_ETL_OUT   ?= $(ML_PIPE)/data/agda-algebras
AGDA_ALGEBRAS_TRAIN_PQ  ?= $(AGDA_ALGEBRAS_ETL_OUT)/train.parquet
AGDA_ALGEBRAS_TEST_PQ   ?= $(AGDA_ALGEBRAS_ETL_OUT)/test.parquet

# Smoke controls
AGDA_ALGEBRAS_SMOKE_SHARDS ?= 3
AGDA_ALGEBRAS_SMOKE_LINES  ?= 2000

_check-etl-agda-algebras-contract:
	@set -euo pipefail; \
	CONF="$(CONFIG_AGDA_ALGEBRAS)"; \
	[ -f "$$CONF" ] || { echo "❌ ERROR: missing config: $$CONF"; exit 1; }; \
	grep -Eq '^[[:space:]]*merged_path:[[:space:]]*"?data/agda-algebras/raw/jsonl/combined\.jsonl"?$$' "$$CONF" \
	  || { echo "❌ ERROR: $$CONF missing/changed input.merged_path (expected combined.jsonl contract)"; exit 2; }; \
	grep -Eq '^[[:space:]]*base_path:[[:space:]]*"?ml-pipeline/data/agda-algebras"?$$' "$$CONF" \
	  || { echo "❌ ERROR: $$CONF missing/changed output.base_path (expected ml-pipeline/data/agda-algebras contract)"; exit 2; }

## ------------------------------------------------------------------------------
# ETL tests (Scala)
#
# These validate:
#   - Parquet outputs exist
#   - schema matches PreprocessAgdaSchema (contract)
#   - rowcount > 0
#
# Run all ETL tests:
#   make etl-test
# Run just the Agda ETL smoke spec:
#   make etl-test-preprocess-agda
etl-test: _check-sbt _check-java-home _check-spark
	@set -euo pipefail; \
	echo ">> [etl-test] sbt project etl test"; \
	cd "$(ML_PIPE)" && $(SBT) $(SBT_FLAGS) "project etl" test

etl-test-preprocess-agda: _check-sbt _check-java-home _check-spark
	@set -euo pipefail; \
	echo ">> [etl-test-preprocess-agda] testOnly etl.PreprocessAgdaSpec"; \
	cd "$(ML_PIPE)" && $(SBT) $(SBT_FLAGS) "project etl" "testOnly etl.PreprocessAgdaSpec"


## ------------------------------------------------------------------------------
# Proof-completion dataset builder (smoke)
#
# Runs the Scala builder against a committed fixture JSONL and validates:
#   - rowcount > 0
#   - every row has schemaVersion == proof-completion.v0
#
# Fixture file suggestion:
#   ml-pipeline/etl/src/test/resources/proof-completion.smoke.jsonl
#   (You can populate it by copying the JSONL lines used in BuildProofCompletionDatasetSpec.)
#
PROOF_COMPLETION_SCHEMA             ?= proof-completion.v0
PROOF_COMPLETION_FIXTURE_JSONL      ?= $(ML_PIPE)/etl/src/test/resources/proof-completion.smoke.jsonl
PROOF_COMPLETION_SMOKE_LIMIT        ?= 200
PROOF_COMPLETION_SMOKE_OUTDIR       ?= $(ML_PIPE)/data/proof-completion-smoke
PROOF_COMPLETION_SMOKE_OUT_JSONL    ?= $(PROOF_COMPLETION_SMOKE_OUTDIR)/proof_completion.jsonl
PROOF_COMPLETION_VALIDATE           ?= $(PROJECT_ROOT)/scripts/python/utils/validate_proof_completion_dataset.py

etl-proof-completion-dataset-smoke: _ensure-dirs _check-sbt _check-java-home
	@set -euo pipefail; \
	IN="$(PROOF_COMPLETION_FIXTURE_JSONL)"; \
	OUT="$(PROOF_COMPLETION_SMOKE_OUT_JSONL)"; \
	[ -f "$$IN" ] || { \
	  echo "❌ ERROR: missing fixture JSONL: $$IN"; \
	  echo "   Add a small committed fixture (e.g. copy lines from BuildProofCompletionDatasetSpec)."; \
	  exit 1; \
	}; \
	[ -f "$(PROOF_COMPLETION_VALIDATE)" ] || { \
	  echo "❌ ERROR: missing validator script: $(PROOF_COMPLETION_VALIDATE)"; \
	  echo "   Expected: scripts/python/utils/validate_proof_completion_dataset.py"; \
	  exit 1; \
	}; \
	mkdir -p "$(PROOF_COMPLETION_SMOKE_OUTDIR)"; \
	rm -f "$$OUT"; \
	echo ">> [etl-proof-completion-dataset-smoke] in     : $$IN"; \
	echo ">> [etl-proof-completion-dataset-smoke] out    : $$OUT"; \
	echo ">> [etl-proof-completion-dataset-smoke] limit  : $(strip $(PROOF_COMPLETION_SMOKE_LIMIT))"; \
	cd "$(ML_PIPE)" && \
	  $(SBT) $(SBT_FLAGS) "project etl" \
	    "runMain etl.BuildProofCompletionDataset --in $$IN --out $$OUT --limit $(strip $(PROOF_COMPLETION_SMOKE_LIMIT)) --strict"; \
	[ -s "$$OUT" ] || { echo "❌ ERROR: output missing/empty: $$OUT"; exit 2; }; \
	python3 "$(PROOF_COMPLETION_VALIDATE)" \
	  --in "$$OUT" \
	  --schema-version "$(PROOF_COMPLETION_SCHEMA)" \
	  --min-rows 1; \
	echo "✅ proof-completion dataset smoke OK"



## ------------------------------------------------------------------------------
# Full ETL (merges all shards -> combined.jsonl, then runs Spark ETL)
etl-agda-algebras: _ensure-dirs _check-sbt _check-java-home _check-spark _check-etl-agda-algebras-contract
	@set -euo pipefail; \
	echo ">> [etl-agda-algebras] config : $(CONFIG_AGDA_ALGEBRAS)"; \
	[ -d "$(AGDA_ALGEBRAS_JSONL_DIR)" ] || { \
	  echo "❌ ERROR: Input directory '$(AGDA_ALGEBRAS_JSONL_DIR)' does not exist."; \
	  echo "   Run 'make extract-lib LIB_NAME=agda-algebras' first to generate JSONL shards."; \
	  exit 1; \
	}; \
	rm -f "$(AGDA_ALGEBRAS_COMBINED)"; \
	SHARDS_N="$$(find "$(AGDA_ALGEBRAS_JSONL_DIR)" -type f -name '*.jsonl' ! -name 'combined.jsonl' | wc -l | tr -d ' ')"; \
	echo ">> [etl-agda-algebras] merge  : $$SHARDS_N shards -> $(AGDA_ALGEBRAS_COMBINED)"; \
	[ "$$SHARDS_N" -gt 0 ] || { \
	  echo "❌ ERROR: no shard .jsonl files found under $(AGDA_ALGEBRAS_JSONL_DIR)"; \
	  echo "   Try: find data/agda-algebras/raw -name '*.jsonl' -type f"; \
	  exit 2; \
	}; \
	find "$(AGDA_ALGEBRAS_JSONL_DIR)" -type f -name '*.jsonl' ! -name 'combined.jsonl' -print0 \
	  | LC_ALL=C sort -z \
	  | xargs -0 -r cat > "$(AGDA_ALGEBRAS_COMBINED)"; \
	[ -s "$(AGDA_ALGEBRAS_COMBINED)" ] || { \
	  echo "❌ ERROR: merged JSONL is missing/empty: $(AGDA_ALGEBRAS_COMBINED)"; \
	  exit 2; \
	}; \
	echo "✅ wrote $(AGDA_ALGEBRAS_COMBINED)"; \
	echo ">> [etl-agda-algebras] etl    : $(AGDA_ALGEBRAS_ETL_OUT)/{train,test}.parquet"; \
	mkdir -p "$(AGDA_ALGEBRAS_ETL_OUT)"; \
	cd "$(ML_PIPE)" && \
	  $(SBT) $(SBT_FLAGS) "project etl" "runMain etl.PreprocessAgda $(AGDA_ALGEBRAS_COMBINED) $(AGDA_ALGEBRAS_ETL_OUT)"; \
	[ -s "$(AGDA_ALGEBRAS_TRAIN_PQ)" ] || { echo "❌ ERROR: missing $(AGDA_ALGEBRAS_TRAIN_PQ)"; exit 2; }; \
	[ -s "$(AGDA_ALGEBRAS_TEST_PQ)"  ] || { echo "❌ ERROR: missing $(AGDA_ALGEBRAS_TEST_PQ)"; exit 2; }; \
	echo ">> [etl-agda-algebras] test   : etl.PreprocessAgdaSpec"; \
	cd "$(ML_PIPE)" && \
	  $(SBT) $(SBT_FLAGS) "project etl" "testOnly etl.PreprocessAgdaSpec"; \
	echo "✅ ETL + tests complete"

## ------------------------------------------------------------------------------
# Smoke ETL (bounded merge) + tests
etl-agda-algebras-smoke: _ensure-dirs _check-sbt _check-java-home _check-spark _check-etl-agda-algebras-contract
	@set -euo pipefail; \
	echo ">> [etl-agda-algebras-smoke] config : $(CONFIG_AGDA_ALGEBRAS)"; \
	[ -d "$(AGDA_ALGEBRAS_JSONL_DIR)" ] || { \
	  echo "❌ ERROR: Input directory '$(AGDA_ALGEBRAS_JSONL_DIR)' does not exist."; \
	  echo "   Run 'make extract-lib-smoke' or 'make extract-lib' first."; \
	  exit 1; \
	}; \
	rm -f "$(AGDA_ALGEBRAS_COMBINED)"; \
	SHARDS_N="$$(find "$(AGDA_ALGEBRAS_JSONL_DIR)" -type f -name '*.jsonl' ! -name 'combined.jsonl' | wc -l | tr -d ' ')"; \
	echo ">> [etl-agda-algebras-smoke] merge  : $$SHARDS_N shards (smoke) -> $(AGDA_ALGEBRAS_COMBINED)"; \
	[ "$$SHARDS_N" -gt 0 ] || { \
	  echo "❌ ERROR: no shard .jsonl files found under $(AGDA_ALGEBRAS_JSONL_DIR)"; \
	  echo "   Try: find data/agda-algebras/raw -name '*.jsonl' -type f"; \
	  exit 2; \
	}; \
	find "$(AGDA_ALGEBRAS_JSONL_DIR)" -type f -name '*.jsonl' ! -name 'combined.jsonl' -print0 \
	  | LC_ALL=C sort -z \
	  | head -z -n $(strip $(AGDA_ALGEBRAS_SMOKE_SHARDS)) \
	  | xargs -0 -r cat \
	  | head -n $(strip $(AGDA_ALGEBRAS_SMOKE_LINES)) > "$(AGDA_ALGEBRAS_COMBINED)"; \
	[ -s "$(AGDA_ALGEBRAS_COMBINED)" ] || { echo "❌ ERROR: smoke merged JSONL empty: $(AGDA_ALGEBRAS_COMBINED)"; exit 2; }; \
	echo ">> [etl-agda-algebras-smoke] etl  : $(AGDA_ALGEBRAS_ETL_OUT)/{train,test}.parquet"; \
	cd "$(ML_PIPE)" && \
	  $(SBT) $(SBT_FLAGS) "project etl" "runMain etl.PreprocessAgda $(AGDA_ALGEBRAS_COMBINED) $(AGDA_ALGEBRAS_ETL_OUT)"; \
	[ -s "$(AGDA_ALGEBRAS_TRAIN_PQ)" ] || { echo "❌ ERROR: missing $(AGDA_ALGEBRAS_TRAIN_PQ)"; exit 2; }; \
	[ -s "$(AGDA_ALGEBRAS_TEST_PQ)"  ] || { echo "❌ ERROR: missing $(AGDA_ALGEBRAS_TEST_PQ)"; exit 2; }; \
	echo ">> [etl-agda-algebras-smoke] test : etl.PreprocessAgdaSpec"; \
	cd "$(ML_PIPE)" && \
	  $(SBT) $(SBT_FLAGS) "project etl" "testOnly etl.PreprocessAgdaSpec"; \
	echo "✅ smoke ETL + tests complete"
# ------------------------------------------------------------------------------


# 2.5.2. Python Filter (filter_jsonl.py): create cleaned dataset
#        (non-empty type/proof, optional length thresholds)
filter: $(VENV_DEPS)
	@if [ ! -s "$(TRAIN_DATA)" ]; then \
	  echo "ERROR: TRAIN_DATA missing at $(TRAIN_DATA). Set TRAIN_DATA=... or run 'make extract'."; \
	  exit 1; \
	fi
	@echo ">> [filter] $(TRAIN_DATA) -> $(DATA_FILTERED)"
	@$(PY_RUN) $(ML_PIPE_PY_MODEL)/filter_jsonl.py \
	  --input "$(TRAIN_DATA)" \
	  --out "$(DATA_FILTERED)" \
	  --min-type-len "$(MIN_TYPE_LEN)" \
	  --min-proof-len "$(MIN_PROOF_LEN)"
	@ROWS="$$(wc -l < "$(DATA_FILTERED)" | tr -d ' ')"; \
	if [ "$$ROWS" -eq 0 ]; then \
	  echo "❌ filter produced 0 rows: lower MIN_TYPE_LEN/MIN_PROOF_LEN or ensure proofs exist"; \
	  exit 2; \
	fi
	@echo "✅ filtered dataset: $(DATA_FILTERED)"


# ------------------------------------------------------------------------------
# 2.5.3. New Python Trainer
#
# Committed smoke dataset (override if/when moved)
RETRIEVAL_DATASET_SMOKE ?= ml-pipeline/etl/src/test/resources/proof-completion.smoke.jsonl
# Canonical artifact path (checked into _build? no: this is a generated artifact)
RETRIEVAL_MODEL ?= models/proof_completion/retrieval_v0.pkl

# 2.5.3.0. Train target: `train-retrieval-smoke`
# Train a deterministic artifact from committed smoke dataset and writes canonical pickle.
train-retrieval-smoke:
	@set -euo pipefail; \
	if [ ! -f "$(RETRIEVAL_DATASET_SMOKE)" ]; then \
	  echo "ERROR: missing smoke dataset: $(RETRIEVAL_DATASET_SMOKE)"; \
	  echo "       (override RETRIEVAL_DATASET_SMOKE=... if needed)"; \
	  exit 1; \
	fi
	@mkdir -p "$(dir $(RETRIEVAL_MODEL))"
	@echo ">> training retrieval artifact"
	cd ml-pipeline && $(PY) python/model/train_retrieval.py \
	  --in  "$(abspath $(RETRIEVAL_DATASET_SMOKE))" \
	  --out "$(abspath $(RETRIEVAL_MODEL))"
	@test -s "$(RETRIEVAL_MODEL)" || { echo "ERROR: artifact missing/empty: $(RETRIEVAL_MODEL)"; exit 1; }
	@echo "✅ wrote $(RETRIEVAL_MODEL)"

# 2.5.3.1. Eval wrapper: `eval-proof-completion-smoke-retrieval`
# Run existing smoke evaluator using retrieval policy + model artifact.
eval-proof-completion-smoke-retrieval: train-retrieval-smoke
	@echo ">> eval-proof-completion-smoke (retrieval policy)"
	$(MAKE) -C agda-dojang eval-proof-completion-smoke \
	  EVAL_RUN_ID=smoke-retrieval \
	  EVAL_POLICY="python3 python/tools/policy_retrieval.py --model $(abspath $(RETRIEVAL_MODEL))" \
	  EVAL_XFAIL=FixtureLambda


# ------------------------------------------------------------------------------
# 2.6. Bench: AgdaDojang dojo (still delegated for now)
bench:
	@echo ">> [bench] running AgdaDojang tiny benchmark"
	@$(MAKE) -C $(AGDA_DOJANG) solve

# ------------------------------------------------------------------------------
# 2.7. Scala Dataset Utilities (DatasetStats, PremiseEval)
DATASET ?= $(DATA_TRAIN)

dataset-stats:
	@if [ ! -s "$(DATASET)" ]; then \
	  echo "✖ DATASET missing or empty: $(DATASET)"; \
	  echo "  Provide it or override: make dataset-stats DATASET=../data/train.jsonl"; \
	  exit 1; \
	fi
	@echo "📊 [dataset-stats] on $(DATASET) (TOP=$(TOP))"
	cd $(STRUX_DRIVER) && \
	  $(SBT) $(SBT_FLAGS) "runMain struxdriver.util.DatasetStats $(DATASET) --top $(TOP)"

dataset-stats-sample: gen-sample
	@$(MAKE) dataset-stats DATASET="$(SAMPLE_JSONL)" TOP="$(TOP)"

premise-eval-quick-sample: gen-sample
	@$(MAKE) premise-eval-quick DATASET="$(SAMPLE_JSONL)" SPLIT="$(SPLIT)"

premise-eval: extract
	@$(MAKE) premise-eval-quick DATASET="$(DATA_TRAIN)" K="$(K)" SPLIT="$(SPLIT)"

premise-eval-quick:
	@if [ ! -s "$(DATASET)" ]; then \
	  echo "✖ DATASET missing or empty: $(DATASET)"; \
	  echo "  Provide it or override: make premise-eval-quick DATASET=../data/train.jsonl"; \
	  exit 1; \
	fi
	@echo "→ [premise-eval] on $(DATASET) (K=$(K) SPLIT=$(SPLIT))"
	cd $(STRUX_DRIVER) && \
	  $(SBT) $(SBT_FLAGS) "runMain struxdriver.util.PremiseEval $(DATASET) --k $(K) --split $(SPLIT)"

# ------------------------------------------------------------------------------
# 2.8. Top-level smoke tests
SMOKE_TARGETS  ?= gen-sample dataset-stats-sample premise-eval-quick-sample extract test backend-smoke
LOG_DIR        ?= $(DATA)/make-logs/$(shell date -u +"%Y%m%dT%H%M%SZ")
export LOG_DIR

smoke:
	@mkdir -p "$(LOG_DIR)"
	@echo "→ Top-level smoke on $$(date -u +\"%Y-%m-%dT%H:%M:%SZ\")"
	@echo "→ logs: $(LOG_DIR)"
	@set -e; \
	for t in $(SMOKE_TARGETS); do \
	  echo "------------------------------------------------------------"; \
	  echo ">>> make $$t"; \
	  start=$$(date +%s); \
	  log="$(LOG_DIR)/$$t.log"; \
	  $(MAKE) --no-print-directory $$t >"$$log" 2>&1 || { \
	    echo "✖ Smoke failed at target: $$t"; \
	    echo "  see: $$log"; \
	    tail -n 60 "$$log" || true; \
	    exit 1; }; \
	  end=$$(date +%s); \
	  echo "✓ $$t ($$((end-start))s)"; \
	done; \
	echo "✓ smoke passed: $(SMOKE_TARGETS)"

smoke-nix:
	@mkdir -p "$(LOG_DIR)"
	@echo "→ Top-level smoke on $$(date -u +\"%Y-%m-%dT%H:%M:%SZ\")"
	@echo "→ logs: $(LOG_DIR)"
	@set -e; \
	for t in $(SMOKE_TARGETS); do \
	  echo "------------------------------------------------------------"; \
	  echo ">>> make $$t"; \
	  start=$$(date +%s); \
	  log="$(LOG_DIR)/$$t.log"; \
	  $(NIX_ALL) "$(MAKE) --no-print-directory $$t" > "$$log" 2>&1 || { \
	    echo "✖ Smoke failed at target: $$t"; \
	    echo "  see: $$log"; \
	    tail -n 60 "$$log" || true; \
	    exit 1; }; \
	  end=$$(date +%s); \
	  echo "✓ $$t ($$((end-start))s)"; \
	done; \
	echo "✓ smoke-nix passed: $(SMOKE_TARGETS)"

gen-sample:
	@echo "→ Generating synthetic dataset: $(SAMPLE_JSONL)"
	cd $(STRUX_DRIVER) && \
	  $(SBT) $(SBT_FLAGS) "runMain struxdriver.util.SampleGen $(SAMPLE_JSONL) --n 16"
	@ls -lh "$(SAMPLE_JSONL)" || true

smoke-sample:
	@$(MAKE) gen-sample
	@$(MAKE) dataset-stats-sample TOP=10
	@$(MAKE) premise-eval-quick-sample

# -----------------------------------------------------------------------------
# 2.9. Proof Completion
#
#
eval-proof-completion eval-proof-completion-smoke demo-proof-completion:
	$(MAKE) -C agda-dojang $@

# ------------------------------------------------------------------------------

# -----------------------------------------------------------------------------
# 2.10. Proof Benchmarks
#
# Gold verification for the M1-5 baseline benchmark (data/benchmarks/): typecheck
# every committed gold solution with Agda and emit a JSON report.  Requires the
# Agda-capable dev shell, e.g.:
#
#     nix develop .#backend --command make eval-benchmark
#     nix develop .#backend --command make eval-benchmark-smoke
#
# The report records wall-clock timing (a top-level `timestamp` and a per-
# obligation `elapsedMs`) as a metric; the run is deterministic *modulo* those
# fields.  eval-benchmark-smoke strips them (scripts/python/normalize_bench_report.py)
# before checking that two runs are byte-identical — matching the agda-dojang
# determinism lane in CI.
BENCHMARK_INDEX        ?= data/benchmarks/benchmark-index.jsonl
BENCHMARK_REPORT_DIR   ?= data/benchmarks/reports
BENCHMARK_REPORT       ?= $(BENCHMARK_REPORT_DIR)/gold-verification.json
# CI smoke slice: one obligation per difficulty tier per benchmark tier (nine
# total): the frozen stdlib tier, the agda-algebras tier, and the stdlib
# haystack tier (#129).
BENCHMARK_SMOKE_IDS    ?= stdlib-nat-plus-identity-l stdlib-nat-plus-comm stdlib-dec-map algebras-overture-lift-lower algebras-homs-comp-hom algebras-kernels-ker-in-con haystack-nat-plus-suc-diag haystack-nat-plus-mono-diag haystack-list-cons-injective-head

.PHONY: eval-benchmark eval-benchmark-gold eval-benchmark-smoke

# Full run: verify every committed gold solution; write $(BENCHMARK_REPORT).
eval-benchmark eval-benchmark-gold: _check-sbt
	@mkdir -p "$(BENCHMARK_REPORT_DIR)"
	@echo ">> [eval-benchmark] verifying gold solutions from $(BENCHMARK_INDEX)"
	cd "$(STRUX_DRIVER)" && $(SBT) $(SBT_FLAGS) \
	  "runMain struxdriver.benchmark.EvalBenchmark --verify-gold --index $(CURDIR)/$(BENCHMARK_INDEX) --out-dir $(CURDIR)/$(BENCHMARK_REPORT_DIR) --project-root $(CURDIR)"
	@echo ">> [eval-benchmark] report written to $(BENCHMARK_REPORT)"

# Smoke slice for CI: the BENCHMARK_SMOKE_IDS subset (one obligation per
# difficulty tier per benchmark tier, nine in all), plus a determinism check that
# the report is byte-identical across two runs once the wall-clock fields are
# stripped.
eval-benchmark-smoke: _check-sbt
	@set -euo pipefail; \
	sel="$$(printf '%s\n' $(BENCHMARK_SMOKE_IDS) | sed 's/.*/"id":"&"/' | paste -sd'|' -)"; \
	smoke_index="$$(mktemp)"; out1="$$(mktemp -d)"; out2="$$(mktemp -d)"; \
	trap 'rm -rf "$$smoke_index" "$$out1" "$$out2"' EXIT; \
	grep -E "$$sel" "$(BENCHMARK_INDEX)" > "$$smoke_index"; \
	n="$$(wc -l < "$$smoke_index" | tr -d ' ')"; \
	echo ">> [eval-benchmark-smoke] $$n obligations: $(BENCHMARK_SMOKE_IDS)"; \
	( cd "$(STRUX_DRIVER)" && $(SBT) $(SBT_FLAGS) \
	    "runMain struxdriver.benchmark.EvalBenchmark --verify-gold --index $$smoke_index --out-dir $$out1 --project-root $(CURDIR)" \
	    "runMain struxdriver.benchmark.EvalBenchmark --verify-gold --index $$smoke_index --out-dir $$out2 --project-root $(CURDIR)" ); \
	$(PY) scripts/python/normalize_bench_report.py "$$out1/gold-verification.json" > "$$out1/norm.json"; \
	$(PY) scripts/python/normalize_bench_report.py "$$out2/gold-verification.json" > "$$out2/norm.json"; \
	if ! diff -u "$$out1/norm.json" "$$out2/norm.json"; then \
	  echo "[eval-benchmark-smoke] FAIL: report is not deterministic (modulo wall-clock)"; exit 1; \
	fi; \
	$(PY) -c "import json,sys; sys.exit(0 if json.load(open('$$out1/gold-verification.json')).get('allPassed') else 1)" || { \
	  echo "[eval-benchmark-smoke] FAIL: a gold solution did not typecheck"; exit 1; }; \
	echo "[eval-benchmark-smoke] OK: $$n/$$n gold solutions verified; report deterministic (modulo wall-clock)"

# Proof-search P0 (issue #113, sub-issue #119): the single-step harness over
# the M1-5 benchmark, driving agda-mcp as its oracle, and the oracle-time vs
# proposal-time measurement that settles the host-language fork.  Like the
# eval-benchmark targets these need the Agda-capable dev shell (sbt + cabal +
# the pinned agda), e.g.:
#
#     nix develop .#backend --command make proof-search-single-step
#     nix develop .#backend --command make proof-search-split
#
# Outputs land under $(PROOF_SEARCH_OUT_DIR)/<run-id>/ (gitignored):
# results.jsonl (eval-proof-completion.v0 attempt rows), timing.jsonl
# (proof-search-timing.v0), report.json (the split, per pass and tier).
PROOF_SEARCH_OUT_DIR ?= data/benchmarks/reports/proof-search
PROOF_SEARCH_ID      ?= stdlib-nat-plus-identity-l
PROOF_SEARCH_RUN_ID  ?= run-$(shell date -u +%Y%m%dT%H%M%SZ)
PROOF_SEARCH_TIMEOUT ?= 600
PROOF_SEARCH_PASSES  ?= 2

# Resolve the agda-mcp server binary: respect a caller-set AGDA_MCP_BIN, else
# build and ask cabal (exe:agda-mcp — the lib target trips Cabal-7130).
define RESOLVE_AGDA_MCP_BIN
  if [ -z "$${AGDA_MCP_BIN:-}" ]; then \
    $(call run_backend,cd "$(AGDA_MCP_DIR)" && cabal build -v0 exe:agda-mcp); \
    AGDA_MCP_BIN="$$( \
      $(call run_backend,cd "$(AGDA_MCP_DIR)" && cabal list-bin exe:agda-mcp) \
        | tr -d '\r' | awk '/agda-mcp$$/ {p=$$NF} END {print p}' )"; \
  fi; \
  test -n "$$AGDA_MCP_BIN" || { echo "ERROR: could not resolve the agda-mcp binary"; exit 1; }
endef

# Resolve the agda-strux extractor the agent bench's judge drives, building
# it first (like RESOLVE_AGDA_MCP_BIN; the extraction lanes' resolver does not
# build, since a fresh worktree has no dist-newstyle).
define RESOLVE_AGDA_JSON_BIN_BUILT
  $(call run_backend,cd "$(AGDA_STRUX_DIR)" && cabal build -v0 exe:agda-json); \
  $(RESOLVE_AGDA_JSON_BIN)
endef

.PHONY: proof-search-single-step proof-search-split proof-search-it

# One obligation (PROOF_SEARCH_ID), k stub candidates, one pass: which close it?
proof-search-single-step: _check-sbt
	@set -e; $(RESOLVE_AGDA_MCP_BIN); \
	echo ">> [proof-search-single-step] $(PROOF_SEARCH_ID) against $$AGDA_MCP_BIN"; \
	cd "$(STRUX_DRIVER)" && $(SBT) $(SBT_FLAGS) \
	  "runMain struxdriver.search.SingleStepHarness --index $(CURDIR)/$(BENCHMARK_INDEX) --ids $(PROOF_SEARCH_ID) --out-dir $(CURDIR)/$(PROOF_SEARCH_OUT_DIR) --run-id $(PROOF_SEARCH_RUN_ID) --server-bin $$AGDA_MCP_BIN --project-root $(CURDIR) --server-timeout $(PROOF_SEARCH_TIMEOUT) --passes 1"

# The full M1-5 sweep, twice against one server (pass 2 is the warm pass the
# split is quoted from); prints the oracle-vs-proposal numbers for #113.
proof-search-split: _check-sbt
	@set -e; $(RESOLVE_AGDA_MCP_BIN); \
	echo ">> [proof-search-split] full M1-5 sweep, $(PROOF_SEARCH_PASSES) passes, against $$AGDA_MCP_BIN"; \
	cd "$(STRUX_DRIVER)" && $(SBT) $(SBT_FLAGS) \
	  "runMain struxdriver.search.SingleStepHarness --index $(CURDIR)/$(BENCHMARK_INDEX) --all --out-dir $(CURDIR)/$(PROOF_SEARCH_OUT_DIR) --run-id $(PROOF_SEARCH_RUN_ID) --server-bin $$AGDA_MCP_BIN --project-root $(CURDIR) --server-timeout $(PROOF_SEARCH_TIMEOUT) --passes $(PROOF_SEARCH_PASSES)"

# The live #112 regression test (SingleStepIntegrationSpec) against the real
# server; the pure twin runs in plain `make test`.
proof-search-it: _check-sbt
	@set -e; $(RESOLVE_AGDA_MCP_BIN); \
	echo ">> [proof-search-it] live two-obligation regression against $$AGDA_MCP_BIN"; \
	cd "$(STRUX_DRIVER)" && AGDA_MCP_BIN="$$AGDA_MCP_BIN" AGDA_NATIVE_AIR_ROOT="$(CURDIR)" $(SBT) $(SBT_FLAGS) \
	  "testOnly struxdriver.search.SingleStepIntegrationSpec"

# Proof-search P1 (issue #122): the beam loop over the P0 state model with the
# fixed action space (closers, goal-context assumptions, imported-lemma
# applications with binder counts from lane type_of).  Tunables mirror the
# stated #122 defaults; results/fixtures/timing land on the shared eval JSONL
# schema under $(PROOF_SEARCH_OUT_DIR)/<run-id>/, and the report carries the
# per-tier solve counts that are the phase's headline number.
PROOF_SEARCH_BEAM     ?= 4
PROOF_SEARCH_DEPTH    ?= 6
PROOF_SEARCH_BUDGET   ?= 60
PROOF_SEARCH_DEDUP    ?= script
PROOF_SEARCH_PEEK     ?= on
# P2 retrieval knobs (issue #123).  PROPOSER=retrieval requires CORPUS (the
# server is started with --corpus so the search tools register); EXCLUDE=off
# is the labeled mechanism-control sweep only, never a headline.
PROOF_SEARCH_PROPOSER ?= fixed
PROOF_SEARCH_CORPUS   ?= data/corpora/agda-stdlib/v0/corpus.jsonl
PROOF_SEARCH_RETRIEVE_K ?= 8
PROOF_SEARCH_EXCLUDE  ?= on
PROOF_SEARCH_EXPAND_DEPS ?= off
# The ranking behind retrieval (issue #19): a CandidateScorer by name; the
# default is the placeholder every published sweep ranked with.
PROOF_SEARCH_SCORER   ?= token-overlap
# --corpus is passed only when the retrieval proposer is selected, so the
# fixed baseline drives the identical ten-tool server P1 measured against.
PROOF_SEARCH_CORPUS_ARGS = $(if $(filter retrieval,$(PROOF_SEARCH_PROPOSER)),--corpus $(abspath $(PROOF_SEARCH_CORPUS)) --retrieve-k $(PROOF_SEARCH_RETRIEVE_K) --exclude-target $(PROOF_SEARCH_EXCLUDE) --expand-deps $(PROOF_SEARCH_EXPAND_DEPS) --scorer $(PROOF_SEARCH_SCORER),)
PROOF_SEARCH_LOOP_IDS ?= --all
# Agda's own proof search in the loop (issue #206): off, closer (its term
# proposed first at every state, from Agda's default space), or hints (the
# same with retrieval's accepted lemmas as hints; needs PROPOSER=retrieval).
# The server is started with --auto only when it is on.
PROOF_SEARCH_AUTO     ?= off

.PHONY: proof-search-loop proof-search-loop-it proof-search-retrieval-it

# The full M1-5 beam sweep (or --ids via PROOF_SEARCH_LOOP_IDS="--ids id1,id2").
proof-search-loop: _check-sbt
	@set -e; $(RESOLVE_AGDA_MCP_BIN); \
	echo ">> [proof-search-loop] M1-5 beam search (beam=$(PROOF_SEARCH_BEAM) depth=$(PROOF_SEARCH_DEPTH) budget=$(PROOF_SEARCH_BUDGET) dedup=$(PROOF_SEARCH_DEDUP) peek=$(PROOF_SEARCH_PEEK) proposer=$(PROOF_SEARCH_PROPOSER) auto=$(PROOF_SEARCH_AUTO)) against $$AGDA_MCP_BIN"; \
	cd "$(STRUX_DRIVER)" && $(SBT) $(SBT_FLAGS) \
	  "runMain struxdriver.search.ProofSearchLoop --index $(CURDIR)/$(BENCHMARK_INDEX) $(PROOF_SEARCH_LOOP_IDS) --out-dir $(CURDIR)/$(PROOF_SEARCH_OUT_DIR) --run-id $(PROOF_SEARCH_RUN_ID) --server-bin $$AGDA_MCP_BIN --project-root $(CURDIR) --server-timeout $(PROOF_SEARCH_TIMEOUT) --beam $(PROOF_SEARCH_BEAM) --max-depth $(PROOF_SEARCH_DEPTH) --probe-budget $(PROOF_SEARCH_BUDGET) --dedup $(PROOF_SEARCH_DEDUP) --peek $(PROOF_SEARCH_PEEK) --proposer $(PROOF_SEARCH_PROPOSER) $(PROOF_SEARCH_CORPUS_ARGS) --auto $(PROOF_SEARCH_AUTO)"

# The live full-search regression (LoopIntegrationSpec) against the real
# server; the pure twins run in plain `make test`.
proof-search-loop-it: _check-sbt
	@set -e; $(RESOLVE_AGDA_MCP_BIN); \
	echo ">> [proof-search-loop-it] live full-search regression against $$AGDA_MCP_BIN"; \
	cd "$(STRUX_DRIVER)" && AGDA_MCP_BIN="$$AGDA_MCP_BIN" AGDA_NATIVE_AIR_ROOT="$(CURDIR)" $(SBT) $(SBT_FLAGS) \
	  "testOnly struxdriver.search.LoopIntegrationSpec"

# The live corpus-tool transport test (RetrievalIntegrationSpec, issue #123)
# against the real server started with --corpus on the committed mini-corpus.
proof-search-retrieval-it: _check-sbt
	@set -e; $(RESOLVE_AGDA_MCP_BIN); \
	echo ">> [proof-search-retrieval-it] live corpus-tool transport test against $$AGDA_MCP_BIN"; \
	cd "$(STRUX_DRIVER)" && AGDA_MCP_BIN="$$AGDA_MCP_BIN" AGDA_NATIVE_AIR_ROOT="$(CURDIR)" $(SBT) $(SBT_FLAGS) \
	  "testOnly struxdriver.search.RetrievalIntegrationSpec"

# The offline rank-only instrument (issue #19): replay the retrieval pool
# pipeline over a corpus loaded in-process, against the goal displays a loop
# run recorded, and report the rank of every `target:` / `restates:` lemma
# and recall@k per stratum, in seconds per sweep and without a server.  RECALL_REPORT
# names the run whose goals are replayed; CORPUS is the same corpus that run
# retrieved from; SCORERS is a comma list of CandidateScorer names.
PROOF_SEARCH_RECALL_REPORT  ?=
PROOF_SEARCH_RECALL_SCORERS ?= $(PROOF_SEARCH_SCORER)
PROOF_SEARCH_RECALL_K       ?= 8,32
# A hypothesis-reading scorer over a report without goalContext is refused
# unless this is on; then the affected fixtures are marked degraded.
PROOF_SEARCH_RECALL_ALLOW_UNTYPED ?= off
PROOF_SEARCH_RECALL_OUT     ?= $(PROOF_SEARCH_OUT_DIR)/recall/$(PROOF_SEARCH_RUN_ID).json

.PHONY: proof-search-recall
proof-search-recall: _check-sbt
	@test -n "$(PROOF_SEARCH_RECALL_REPORT)" || { echo "ERROR: set PROOF_SEARCH_RECALL_REPORT=<run>/report.json (the goal displays to replay)"; exit 1; }
	@echo ">> [proof-search-recall] scorers=$(PROOF_SEARCH_RECALL_SCORERS) exclusion=$(PROOF_SEARCH_EXCLUDE) corpus=$(PROOF_SEARCH_CORPUS) goals=$(PROOF_SEARCH_RECALL_REPORT)"
	@cd "$(STRUX_DRIVER)" && $(SBT) $(SBT_FLAGS) \
	  "runMain struxdriver.search.RetrievalRecall --index $(CURDIR)/$(BENCHMARK_INDEX) $(PROOF_SEARCH_LOOP_IDS) --corpus $(abspath $(PROOF_SEARCH_CORPUS)) --report $(abspath $(PROOF_SEARCH_RECALL_REPORT)) --project-root $(CURDIR) --out $(abspath $(PROOF_SEARCH_RECALL_OUT)) --scorers $(PROOF_SEARCH_RECALL_SCORERS) --exclude-target $(PROOF_SEARCH_EXCLUDE) --k $(PROOF_SEARCH_RECALL_K) --allow-untyped-context $(PROOF_SEARCH_RECALL_ALLOW_UNTYPED)"

# Agent-in-the-loop evaluation (issue #154, [M1-10]): one fresh, non-interactive
# `claude -p` session per obligation, with the arm's instrument (issue #162:
# AGENT_BENCH_ARM=mcp gives the agda-mcp tools, shell gives Bash and the pinned
# `agda`, both gives both; AGENT_BENCH_EXPOSE=check_file,fill_hole narrows the
# server's tools to those, issue #191) and Read and Edit on a staged copy of
# the one file, under a turn cap, a wall cap, and a
# cost cap; the final file is judged by the gold verifier's own `agda`
# invocation (with --safe) plus the statement-preservation, escape-hatch, and
# hole gates, and a file that names the library's own lemma for the statement
# is reported `restated`, never `solved`.  Needs the Agda-capable dev shell and
# a logged-in `claude` CLI on PATH:
#
#     nix develop .#backend --command make agent-bench AGENT_BENCH_MODEL=claude-sonnet-5
#
# Outputs land under $(AGENT_BENCH_OUT_DIR)/<run-id>/ (gitignored): report.json
# (the loop's shape: perTier, perStratum, outcomes with turns, per-tool call
# counts, wall, cost, tokens), results.jsonl and fixtures.jsonl
# (eval-proof-completion.v0), and per-subject transcripts (stream-json), final
# files, and judge verdicts under subjects/.  A full arm runs for hours: launch
# it detached (see the running-proof-search-sweeps skill), never as a
# foreground shell.
#
# Another provider (issue #237): export ANTHROPIC_BASE_URL and its credential
# around the target, and the subjects inherit both; protocol.json records the
# base URL (the credential only as "set"), and every credential value is
# scrubbed from what the subjects write.  AGENT_BENCH_PRICES names the price
# table every row's tokens are priced at, beside the client's own figure:
# empty, a fresh run reads data/benchmarks/prices-anthropic.json and a
# re-judge the run's own prices.json (the committed table for a run that has
# none); it is required with another endpoint, where a run whose
# AGENT_BENCH_MODEL has no row in it is refused at start.
#
# A Codex subject (issue #239): AGENT_BENCH_HARNESS=codex runs each subject
# as a `codex exec --json` session instead (the mcp arm only, one at a time),
# for OpenAI's models, logged in with `codex login`; AGENT_BENCH_CODEX_BIN
# names the CLI, AGENT_BENCH_CODEX_CATALOG the pinned model catalog,
# AGENT_BENCH_EFFORT the reasoning effort (empty: the catalog's default for
# the model), and AGENT_BENCH_ALLOW_CREDITS=on lets a sweep run on an account
# that holds ChatGPT credits.  The price table defaults to OpenAI's.  Any
# other AGENT_BENCH_HARNESS is refused.
AGENT_BENCH_OUT_DIR         ?= data/benchmarks/reports/agent-bench
AGENT_BENCH_MODEL           ?= claude-sonnet-5
AGENT_BENCH_ARM             ?= mcp
AGENT_BENCH_EXPOSE          ?=
AGENT_BENCH_IDS             ?= --all
AGENT_BENCH_MAX_TURNS       ?= 30
AGENT_BENCH_WALL_CAP        ?= 900
AGENT_BENCH_MAX_BUDGET_USD  ?= 3.00
AGENT_BENCH_PARALLELISM     ?= 1
AGENT_BENCH_SAFE            ?= on
AGENT_BENCH_PERSIST         ?= off
AGENT_BENCH_CLAUDE_BIN      ?= claude
AGENT_BENCH_CORPUS_STDLIB   ?= data/corpora/agda-stdlib/v0/corpus.jsonl
# agda-algebras rows are given corpus v0.2, cut at the release v3.0.0 that the
# shells register (issue #393); runs before it were given v0.1, cut at 4662373d.
AGENT_BENCH_CORPUS_ALGEBRAS ?= data/corpora/agda-algebras/v0.2/corpus.jsonl
AGENT_BENCH_RUN_ID          ?= agent-$(AGENT_BENCH_MODEL)-$(shell date -u +%Y%m%dT%H%M%SZ)
AGENT_BENCH_PRICES          ?=
AGENT_BENCH_HARNESS         ?= claude
AGENT_BENCH_CODEX_BIN       ?= codex
AGENT_BENCH_CODEX_CATALOG   ?= data/benchmarks/codex-models.json
AGENT_BENCH_EFFORT          ?=
AGENT_BENCH_ALLOW_CREDITS   ?= off

AGENT_BENCH_ARCHIVE_DIR     ?= reports/agent-bench
AGENT_BENCH_ARCHIVE_NO_LOGIN ?=

# The values of the operator's Codex login, one per line, for the archive's
# search of a Codex run (issue #239): the API key and the three tokens, and
# the identity the ID token carries (its claims decoded from base64url).
# Empty values are dropped, since an empty pattern would match everything;
# a claim block that does not decode leaves the other values searched.
AGENT_BENCH_CODEX_LOGIN_JQ = ([.OPENAI_API_KEY, .tokens.access_token, .tokens.refresh_token, .tokens.id_token, .tokens.account_id] + ((.tokens.id_token // "" | split(".") | .[1] // "" | gsub("-"; "+") | gsub("_"; "/") | ((length % 4) as $$n | . + ("===="[0:((4 - $$n) % 4)])) | (try (@base64d | fromjson) catch {}) | if type == "object" then . else {} end) as $$c | [$$c.email, $$c.sub, ($$c["https://api.openai.com/auth"] // {}).chatgpt_user_id, ($$c["https://api.openai.com/auth"] // {}).chatgpt_account_id])) | .[] | strings | select(length > 0)

.PHONY: agent-bench agent-bench-rejudge agent-bench-it agent-bench-archive

# One arm: the model named by AGENT_BENCH_MODEL with the instrument named by
# AGENT_BENCH_ARM, over the whole suite (or AGENT_BENCH_IDS="--ids id1,id2"),
# AGENT_BENCH_PARALLELISM subjects at once.  A run id is one arm.
agent-bench: _check-sbt
	@$(if $(and $(filter 1,$(words $(AGENT_BENCH_HARNESS))),$(filter claude codex,$(AGENT_BENCH_HARNESS))),,$(error AGENT_BENCH_HARNESS must be claude or codex, not '$(AGENT_BENCH_HARNESS)'))set -e; $(RESOLVE_AGDA_MCP_BIN); $(RESOLVE_AGDA_JSON_BIN_BUILT); \
	echo ">> [agent-bench] harness=$(AGENT_BENCH_HARNESS) arm=$(AGENT_BENCH_ARM)$(if $(AGENT_BENCH_EXPOSE), expose=$(AGENT_BENCH_EXPOSE)) model=$(AGENT_BENCH_MODEL) turns=$(AGENT_BENCH_MAX_TURNS) wall=$(AGENT_BENCH_WALL_CAP)s budget=$(AGENT_BENCH_MAX_BUDGET_USD) parallelism=$(AGENT_BENCH_PARALLELISM) run-id=$(AGENT_BENCH_RUN_ID) against $$AGDA_MCP_BIN"; \
	cd "$(STRUX_DRIVER)" && $(SBT) $(SBT_FLAGS) \
	  "runMain struxdriver.agentbench.AgentBench --index $(CURDIR)/$(BENCHMARK_INDEX) $(AGENT_BENCH_IDS) --out-dir $(CURDIR)/$(AGENT_BENCH_OUT_DIR) --run-id $(AGENT_BENCH_RUN_ID) --arm $(AGENT_BENCH_ARM)$(if $(AGENT_BENCH_EXPOSE), --expose $(AGENT_BENCH_EXPOSE)) --server-bin $$AGDA_MCP_BIN --agda-json-bin $$AGDA_JSON_BIN --project-root $(CURDIR) --server-timeout $(PROOF_SEARCH_TIMEOUT) --model $(AGENT_BENCH_MODEL) --max-turns $(AGENT_BENCH_MAX_TURNS) --wall-cap $(AGENT_BENCH_WALL_CAP) --max-budget-usd $(AGENT_BENCH_MAX_BUDGET_USD) --parallelism $(AGENT_BENCH_PARALLELISM) --safe $(AGENT_BENCH_SAFE) --persist-sessions $(AGENT_BENCH_PERSIST) --claude-bin $(AGENT_BENCH_CLAUDE_BIN) --corpus-stdlib $(abspath $(AGENT_BENCH_CORPUS_STDLIB)) --corpus-algebras $(abspath $(AGENT_BENCH_CORPUS_ALGEBRAS))$(if $(AGENT_BENCH_PRICES), --prices $(abspath $(AGENT_BENCH_PRICES)))$(if $(filter codex,$(AGENT_BENCH_HARNESS)), --harness codex --codex-bin $(AGENT_BENCH_CODEX_BIN) --codex-catalog $(abspath $(AGENT_BENCH_CODEX_CATALOG)) --allow-credits $(AGENT_BENCH_ALLOW_CREDITS)$(if $(AGENT_BENCH_EFFORT), --effort $(AGENT_BENCH_EFFORT)))"

# Re-judge a finished run (AGENT_BENCH_RUN_ID=<run-id>): no model is called;
# the archived final files are judged again (the harness's server and the
# extractor answer the judge) and the report rebuilt, so a judge fix never
# costs a sweep; the rows are priced again at AGENT_BENCH_PRICES when it is
# set, else at the run's own prices.json, else (a run made before issue #237)
# at the committed table.  AGENT_BENCH_PARALLELISM rows at a time.  Each
# subject's own record names the arm and the roots it ran with, so
# AGENT_BENCH_ARM matters only to an archive made before that record
# existed, which is the mcp arm.
agent-bench-rejudge: _check-sbt
	@set -e; $(RESOLVE_AGDA_MCP_BIN); $(RESOLVE_AGDA_JSON_BIN_BUILT); \
	echo ">> [agent-bench-rejudge] run-id=$(AGENT_BENCH_RUN_ID)"; \
	cd "$(STRUX_DRIVER)" && $(SBT) $(SBT_FLAGS) \
	  "runMain struxdriver.agentbench.AgentBench --rejudge --index $(CURDIR)/$(BENCHMARK_INDEX) $(AGENT_BENCH_IDS) --out-dir $(CURDIR)/$(AGENT_BENCH_OUT_DIR) --run-id $(AGENT_BENCH_RUN_ID) --arm $(AGENT_BENCH_ARM) --server-bin $$AGDA_MCP_BIN --agda-json-bin $$AGDA_JSON_BIN --project-root $(CURDIR) --server-timeout $(PROOF_SEARCH_TIMEOUT) --parallelism $(AGENT_BENCH_PARALLELISM) --safe $(AGENT_BENCH_SAFE)$(if $(AGENT_BENCH_PRICES), --prices $(abspath $(AGENT_BENCH_PRICES)))"

# The judge against the real server, agda, and extractor (AgentBenchIntegrationSpec):
# a committed gold is solved; the obligation fails on holes; a weakened
# statement, an edited import, a postulate, a wrong proof, and a restatement
# each fail by name, all named by Agda.
agent-bench-it: _check-sbt
	@set -e; $(RESOLVE_AGDA_MCP_BIN); $(RESOLVE_AGDA_JSON_BIN_BUILT); \
	echo ">> [agent-bench-it] the judge against $$AGDA_MCP_BIN and $$AGDA_JSON_BIN"; \
	cd "$(STRUX_DRIVER)" && AGDA_MCP_BIN="$$AGDA_MCP_BIN" AGDA_JSON_BIN="$$AGDA_JSON_BIN" AGDA_NATIVE_AIR_ROOT="$(CURDIR)" $(SBT) $(SBT_FLAGS) \
	  "testOnly struxdriver.agentbench.AgentBenchIntegrationSpec"

# Archive a run that a report quotes (AGENT_BENCH_RUN_ID=<run-id>): the report,
# the JSONL rows, the prompts, and every subject's transcript, verdict, final
# file, and configuration, under $(AGENT_BENCH_ARCHIVE_DIR)/<run-id>/, which is
# committed; for a Codex run (issue #239) also the pinned model catalog and
# each subject's Codex records (configuration, event stream, filtered
# rollout, surface), from which its transcript is derived, and the run is
# refused when any value of the operator's Codex login occurs in it, or when
# that search cannot run (no jq, no login at $CODEX_HOME/auth.json or
# ~/.codex/auth.json, or a login jq cannot read; AGENT_BENCH_ARCHIVE_NO_LOGIN=1
# archives a run whose login is gone, with a warning).  The work copies, the staging server's log, and the .agdai files
# stay behind.  Before anything is copied (issue #237), a run is refused
# when the harness found a credential left in its directory
# (credential-leaks.json), or when the directory holds the value, of 16
# characters or more (the harness's floor), of any exported variable whose
# name says it is a credential or whose value is a URL with userinfo, a
# query, or a fragment; the value is handed to grep on standard input, never
# on its command line.  The harness's own search, whose finding the first
# test reads, also covers the pieces of a value and a base URL's long path
# segments.  The run's prices.json is copied beside
# protocol.json.
agent-bench-archive:
	@set -e; src="$(AGENT_BENCH_OUT_DIR)/$(AGENT_BENCH_RUN_ID)"; dst="$(AGENT_BENCH_ARCHIVE_DIR)/$(AGENT_BENCH_RUN_ID)"; \
	test -f "$$src/report.json" || { echo "ERROR: no report.json under $$src (set AGENT_BENCH_RUN_ID)"; exit 1; }; \
	if [ -f "$$src/credential-leaks.json" ]; then echo "ERROR: the run found credentials in its directory ($$src/credential-leaks.json): not archived"; exit 1; fi; \
	for v in $$(env | sed -n 's/^\([A-Za-z_][A-Za-z0-9_]*\)=.*/\1/p'); do \
	  val=$$(printenv "$$v" || true); \
	  case "$$v" in *[Tt][Oo][Kk][Ee][Nn]*|*[Kk][Ee][Yy]*|*[Ss][Ee][Cc][Rr][Ee][Tt]*|*[Pp][Aa][Ss][Ss][Ww][Oo][Rr][Dd]*|*[Pp][Aa][Ss][Ss][Ww][Dd]*|*[Cc][Rr][Ee][Dd][Ee][Nn][Tt][Ii][Aa][Ll]*|*[Aa][Uu][Tt][Hh]*|*[Hh][Ee][Aa][Dd][Ee][Rr][Ss]*) ;; \
	    *) case "$$val" in *://*@*|*://*\?*|*://*\#*) ;; *) continue;; esac;; esac; \
	  if [ $${#val} -ge 16 ] && printenv "$$v" | grep -rqF --exclude-dir=work -f - "$$src"; then \
	    echo "ERROR: the value of $$v occurs under $$src: not archived"; exit 1; fi; done; \
	if grep -qs '"harness" *: *"codex"' "$$src/protocol.json" "$$src/report.json"; then \
	  command -v jq >/dev/null || { echo "ERROR: jq is needed to search a Codex run for its login's values: not archived"; exit 1; }; \
	  auth="$${CODEX_HOME:-$$HOME/.codex}/auth.json"; \
	  if [ ! -f "$$auth" ]; then \
	    if [ "$(AGENT_BENCH_ARCHIVE_NO_LOGIN)" = 1 ]; then echo "!! no Codex login at $$auth: its values were not searched for"; \
	    else echo "ERROR: no Codex login at $$auth to search the run for: not archived (AGENT_BENCH_ARCHIVE_NO_LOGIN=1 archives without the search)"; exit 1; fi; \
	  else \
	    vals=$$(jq -r '$(AGENT_BENCH_CODEX_LOGIN_JQ)' "$$auth") || { echo "ERROR: cannot read the Codex login at $$auth: not archived"; exit 1; }; \
	    test -n "$$vals" || { echo "ERROR: the Codex login at $$auth holds no value to search for: not archived"; exit 1; }; \
	    if printf '%s\n' "$$vals" | grep -rqF -f - "$$src"; then \
	      echo "ERROR: a value of the Codex login occurs under $$src: not archived"; exit 1; fi; fi; fi; \
	mkdir -p "$$dst/subjects" "$$dst/prompts"; \
	cp "$$src"/report.json "$$src"/results.jsonl "$$src"/fixtures.jsonl "$$dst"/; \
	if [ -f "$$src"/protocol.json ]; then cp "$$src"/protocol.json "$$dst"/; fi; \
	if [ -f "$$src"/prices.json ]; then cp "$$src"/prices.json "$$dst"/; fi; \
	if [ -f "$$src"/codex-models.json ]; then cp "$$src"/codex-models.json "$$dst"/; fi; \
	cp "$$src"/prompts/* "$$dst"/prompts/; \
	for d in "$$src"/subjects/*/; do test -d "$$d" || continue; id=$$(basename "$$d"); mkdir -p "$$dst/subjects/$$id"; \
	  for f in transcript.jsonl outcome.json mcp.json subject.json prompt.txt system-prompt.txt run.json codex-config.toml codex-events.jsonl codex-rollout.jsonl codex-surface.json; do \
	    if [ -f "$$d$$f" ]; then cp "$$d$$f" "$$dst/subjects/$$id/"; fi; done; \
	  if [ -s "$$d"stderr.log ]; then cp "$$d"stderr.log "$$dst/subjects/$$id/"; fi; \
	  if ls "$$d"final/*.agda >/dev/null 2>&1; then mkdir -p "$$dst/subjects/$$id/final"; cp "$$d"final/*.agda "$$dst/subjects/$$id/final/"; fi; \
	done; \
	echo ">> [agent-bench-archive] $$dst: $$(ls "$$dst/subjects" | wc -l) subject(s), $$(du -sh "$$dst" | cut -f1)"





ifeq ($(CI_SKIP_ML),1)
test-ml-pipeline:
	@echo ">> [test-ml-pipeline] skipped (CI_SKIP_ML=1)"
else
test-ml-pipeline: $(VENV_DEPS)
	@if [ ! -d "$(ML_PIPE)" ]; then \
	  echo "⚠️  ml-pipeline directory $(ML_PIPE) not found; skipping Python tests."; \
	else \
	  echo ">> [test-ml-pipeline] pytest in ml-pipeline/ (if tests present)"; \
	  cd $(ML_PIPE) && \
	    . "$(VENV)/bin/activate" && \
	    if find . \( -name 'test_*.py' -o -name '*_test.py' \) | grep -q .; then \
	      python -m pytest -q; \
	    else \
	      echo "No Python tests found in ml-pipeline; skipping pytest."; \
	    fi; \
	fi
endif

test-agda-dojang:
	@if [ ! -d "$(AGDA_DOJANG)" ]; then \
	  echo "⚠️  AgdaDojang directory $(AGDA_DOJANG) not found; skipping."; \
	  exit 0; \
	fi
	@echo "── [test-agda-dojang] Pure Python unit tests (no Agda required) ──"
	cd $(AGDA_DOJANG) && PYTHONPATH=python $(PY) -m pytest -q \
	  python/tests/test_rendering.py \
	  python/tests/test_parse_request.py \
	  python/tests/test_policy_contract.py \
	  python/tests/test_goal_report.py \
	  python/tests/test_agda_probe.py
	@if command -v agda >/dev/null 2>&1; then \
	  echo "── [test-agda-dojang] Agda typecheck (AgdaDojang macros) ──"; \
	  $(MAKE) -C $(AGDA_DOJANG) check; \
	  echo "✅ Agda typecheck passed."; \
	else \
	  echo "⚠️  Agda not found on PATH; skipping macro typecheck."; \
	fi


test-agda-dojang-integration:
	@if [ ! -d "$(AGDA_DOJANG)" ]; then \
	  echo "⚠️  AgdaDojang directory $(AGDA_DOJANG) not found; skipping."; \
	  exit 0; \
	fi
	@if ! command -v agda >/dev/null 2>&1; then \
	  echo "⚠️  Agda not found on PATH; skipping AgdaDojang integration tests."; \
	  exit 0; \
	fi
	@echo "── [test-agda-dojang-integration] Python integration tests (requires Agda) ──"
	cd $(AGDA_DOJANG) && PYTHONPATH=python $(PY) -m pytest -q \
	  python/tests/test_eval_fixture_policy_request.py \
	  python/tests/test_policy_fixture.py
	@echo "✅ AgdaDojang integration tests passed."


.PHONY: test-agda-dojang-all
test-agda-dojang-all: test-agda-dojang test-agda-dojang-integration
	@echo "✅ All AgdaDojang tests passed."


test-all: test-strux-driver test-ml-pipeline test-agda-dojang test-scripts-python backend-test
	@echo "✅ test-all completed."

test-integration: ## Run strux-driver end-to-end integration tests
	@echo ">> [test-integration] sbt testOnly *AgdaEndToEndSpec in strux-driver/"
	cd strux-driver && sbt "testOnly *AgdaEndToEndSpec"


# ==============================================================================
# Section 3 — Legacy and misc
# ==============================================================================
#
# + `extract-algebras-legacy`
# + older ETL demos / stats if not used
# + `tree`, `wipe`, `clean`
#
# LEGACY TARGETS (keep for now, for reference and backward compatibility)
#
# Keep the old wrapper, but rename it so it stops clobbering the backend target
extract-algebras-legacy: _ensure-dirs _check-sbt
	@if [ ! -d "$(AGDA_ALGEBRAS_SRC)" ]; then \
	  echo "ERROR: AGDA_ALGEBRAS_SRC not found at '$(AGDA_ALGEBRAS_SRC)'."; \
	  echo "       Override AGDA_ALGEBRAS_ROOT=/path/to/agda-algebras"; \
	  exit 1; \
	fi
	@$(MAKE) extract EXTRACT_INPUT="$(AGDA_ALGEBRAS_SRC)" DATA_TRAIN="$(DATA_ALGEBRAS)"


# ------------------------------------------------------------------------------
# 10) Cleaning
clean:
	@rm -f $(DATA_TRAIN) $(RAW_JSON)

wipe:
	@echo "🧹 wipe generated artifacts"
	@rm -f $(RAW_JSON) $(DATA_TRAIN)
	@rm -rf $(ML_PIPE_FEATURES) $(ML_PIPE_MODELS)
	@echo "✅ wipe complete"


# ------------------------------------------------------------------------------
# 10.5) The demo site (issue 85)
#
# Two steps, both reading only what is committed and neither touching the
# network.  `demo-data` reduces the agent-bench archive to one small JSON per
# replay plus the numbers, refusing to write anything if a number disagrees
# with ADR 0001 section 9 or if an absolute path from the sweep machine
# survived normalization.  `demo-site` renders the page from those and copies
# web/assets beside it.  Both outputs are gitignored: the archive is what is
# committed, and the page is rebuilt from it.  `demo-check` is the first of
# demo-data's refusals alone (issue 215): both of section 9's tables, the
# agent arms' and the attribution arms', regenerated from the run reports and
# compared cell for cell, with nothing written.
.PHONY: demo demo-data demo-site demo-check demo-clean

DEMO_DATA_DIR       ?= data/demo
DEMO_SITE_DIR       ?= site
# The generators import scripts.python.demo and scripts.python.utils, so the
# repository root has to be importable; CORPUS_PY already says exactly that.
DEMO_PY              = $(CORPUS_PY)

# Sequenced through recursive make rather than declared as two prerequisites:
# prerequisites are independent to make, so `make -j demo` could render the
# page from a data directory the first step was still writing.
demo:
	@$(MAKE) demo-data
	@$(MAKE) demo-site

demo-data:
	@echo ">> [demo-data] reports/agent-bench/ -> $(DEMO_DATA_DIR)"
	@$(DEMO_PY) -m scripts.python.demo.build_data --repo "$(PROJECT_ROOT)" --out "$(DEMO_DATA_DIR)"

demo-site:
	@echo ">> [demo-site] $(DEMO_DATA_DIR) -> $(DEMO_SITE_DIR)/index.html"
	@$(DEMO_PY) -m scripts.python.demo.build_site --repo "$(PROJECT_ROOT)" --data "$(DEMO_DATA_DIR)" --out "$(DEMO_SITE_DIR)"

demo-check:
	@echo ">> [demo-check] reports/agent-bench/ against ADR 0001 section 9"
	@$(DEMO_PY) -m scripts.python.demo.numbers --repo "$(PROJECT_ROOT)"

demo-clean:
	@echo ">> [demo-clean] removing $(DEMO_DATA_DIR) and $(DEMO_SITE_DIR)"
	@rm -rf "$(DEMO_DATA_DIR)" "$(DEMO_SITE_DIR)"

# ------------------------------------------------------------------------------
# 10.6) The project site (issue 169)
#
# MkDocs Material over a curated subset of docs/, with the demo page carried
# in as the standalone document it is.  Two output directories, deliberately
# distinct: `site/` (DEMO_SITE_DIR) is the demo page alone, as `make demo-site`
# has always written it, and `public/` (SITE_OUT_DIR) is the whole published
# tree, with the demo copied under public/demo/ by scripts/python/site/
# demo_hook.py.  MkDocs' own default output directory is also `site/`, which
# is why the whole site does not use it.  Both are gitignored; nothing
# generated is committed.
#
# `mkdocs` comes from `nix develop .#site` (the primary path; pinned in
# flake.nix) or from `pip install -r requirements.txt` (the fallback); the
# site-pins-check target and the flake's site-requirements-pins check keep
# the two on the same versions.  `make demo-data` and `make demo-site` keep
# working on their own; they are what the demo tests drive.
.PHONY: site site-serve site-check site-test site-pins-check site-clean _check-mkdocs

SITE_OUT_DIR      ?= public
MKDOCS            ?= mkdocs
SITE_PORT         ?= 8000
SITE_REQS         ?= requirements.txt
# The path the site is served under, for the link check's root-absolute
# links (the 404 page's).  Mirrors site_url in mkdocs.yml; the custom-domain
# cutover (issue 177) moves both to "/".
SITE_URL_PATH     ?= /agda-native-air/

_check-mkdocs:
	@command -v "$(MKDOCS)" >/dev/null 2>&1 || { \
	  echo "error: $(MKDOCS) not found on PATH"; \
	  echo "       enter the site shell:  nix develop .#site"; \
	  echo "       or install the pinned fallback:  python3 -m venv .venv && .venv/bin/pip install -r $(SITE_REQS), then put .venv/bin on PATH"; \
	  exit 1; }

# Sequenced through recursive make, like `demo`: the MkDocs build reads the
# demo's output, so the two must not run in parallel.
# SOURCE_DATE_EPOCH is unset for the MkDocs run: a Nix shell sets it to
# 1980-01-01, and MkDocs would stamp that date into every <lastmod> of the
# sitemap, which tells a crawler the site has not changed in decades.  With
# it unset the sitemap carries the build's own date, as it does outside Nix.
site: _check-mkdocs
	@$(MAKE) demo
	@echo ">> [site] docs/ + $(DEMO_SITE_DIR)/ -> $(SITE_OUT_DIR)/"
	@env -u SOURCE_DATE_EPOCH AIR_DEMO_DIR="$(DEMO_SITE_DIR)" $(MKDOCS) build --strict --site-dir "$(SITE_OUT_DIR)"

site-serve: _check-mkdocs
	@$(MAKE) demo
	@env -u SOURCE_DATE_EPOCH AIR_DEMO_DIR="$(DEMO_SITE_DIR)" $(MKDOCS) serve --dev-addr 127.0.0.1:$(SITE_PORT)

site-check:
	@$(CORPUS_PY) -m scripts.python.site.check_site "$(SITE_OUT_DIR)" --site-prefix "$(SITE_URL_PATH)"

site-test:
	@$(CORPUS_PY) -m pytest -q scripts/python/tests/test_demo_*.py scripts/python/tests/test_site_*.py

site-pins-check:
	@$(CORPUS_PY) -m scripts.python.site.check_requirements_pins "$(SITE_REQS)"

site-clean:
	@echo ">> [site-clean] removing $(SITE_OUT_DIR)"
	@rm -rf "$(SITE_OUT_DIR)"

# ------------------------------------------------------------------------------
# 11) Utility: tree
TREE_IGNORE := .gitignore|.vscode|_build|.metals|.bloop|.tmp_*|.scratch_*|__pycache__|*.agdai|share|.git|.direnv|.venv|.mypy_cache|.pytest_cache|target|project|node_modules

tree:
	@echo ">> Clean directory tree (excluding: '$(TREE_IGNORE)')"
	@if command -v tree >/dev/null 2>&1; then \
	  tree -a -I '$(TREE_IGNORE)' -F; \
	else \
	  echo "(hint: install 'tree' for nicer output)"; \
	  find . \
	    -path "*/_build" -prune -o \
	    -path "./.metals" -prune -o \
	    -path "*/.bloop" -prune -o \
	    -path "*/__pycache__" -prune -o \
	    -name "*.agdai" -prune -o \
	    -name ".git" -prune -o \
	    -name ".direnv" -prune -o \
	    -name ".venv" -prune -o \
	    -name ".mypy_cache" -prune -o \
	    -name ".pytest_cache" -prune -o \
	    -name "target" -prune -o \
	    -print | sed -e 's|^\./||' | awk -F/ '{indent=""; for (i=1;i<NF;i++) indent=indent"  "; print indent "└─ " $$NF}'; \
	fi

# end
