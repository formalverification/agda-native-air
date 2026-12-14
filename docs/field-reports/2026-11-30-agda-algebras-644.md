<!-- File: docs/field-reports/2026-11-30-agda-algebras-644.md -->

# 2026-11-30, agda-algebras: the library as a Nix package with its interfaces

+  **Date**: 2026-11-30.
+  **Harness**: Claude Code 2.1.332.
+  **Model**: Claude Opus 5.5 (Anthropic).
+  **Effort**: high.
+  **Repository**: ualib/agda-algebras.
+  **Issue or pull request**: issue 644, pull request 646.
+  **Tools called**: none.

The session made the library's flake export the library as a package
holding an interface file for every module, built by `agda --build-library`
in the Nix sandbox, and proved that a downstream module checked against the
package loads every interface from the read-only store and checks nothing
else.  The Agda it ran was a three-line scratch module in empty temporary
directories, each with its own libraries file, checked by the store's Agda
under several command-line options; no module of the library changed.

+  **Tools used**.  None.  Every Agda call was a batch `agda` run from a
   temporary directory outside any checkout, or inside a Nix build.
+  **What worked**.  Not exercised.
+  **What was awkward or missing**.  The question was how Agda resolves
   libraries and interfaces from a registry the session wrote itself (a
   libraries file naming two store paths, under a scratch `AGDA_DIR`), and
   whether a given command-line option forces a recheck.  The server
   checks files of the checkout it was started in, with that checkout's
   registry, so a scratch file under another registry and another option
   set is outside what it serves.  A tool that type-checks a file under a
   caller-supplied libraries file and extra Agda options, and reports the
   modules it checked (the `Checking` lines) apart from those it loaded,
   would have served this work; the count of modules checked was the
   measurement.
+  **Command line comparison**.  The command line was the right loop here,
   not for speed but for scope: each probe needed its own environment
   (`AGDA_DIR`, libraries file, options) and its own exit code, and eight
   option variants ran as one shell loop in about a minute.
