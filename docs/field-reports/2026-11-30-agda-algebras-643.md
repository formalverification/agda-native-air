<!-- File: docs/field-reports/2026-11-30-agda-algebras-643.md -->

# 2026-11-30, agda-algebras: precise imports in 125 modules, and a gate

+  **Date**: 2026-11-30.
+  **Harness**: Claude Code 2.1.332.
+  **Model**: Claude Opus 5.5 (Anthropic).
+  **Effort**: high.
+  **Repository**: ualib/agda-algebras.
+  **Issue or pull request**: issue 643, pull request 645.
+  **Tools called**: exports_of 1.

The session rewrote 248 import lines in 125 literate modules, so that no
module that is not a barrel imports a barrel, and added the rule to the
library's barrel checker.  Each name's defining module came from the links of
`agda --html --html-highlight=all` on the library's aggregator (7 s warm for
the whole library and its standard-library closure), read by a scratch
script; the verdict on every line was the whole-library batch check, run five
times (about 70 s each, cold or warm, since the edits spanned the library).
The result type-checks with the same 345 modules as before, and an importer
of the group record now checks 28 modules instead of 91.

+  **Tools used**.  One `exports_of` on the module whose qualified alias
   became a private nested module, to see that its interface gained nothing
   (an empty `modules` list, 20 exports; 1.6 s, a first load).  It answered
   the question exactly and cheaply.
+  **What worked**.  `exports_of` with `module: ""` remains the quickest way
   to see a module's true surface after a scope-only edit.
+  **What was awkward or missing**.  The work needed "which module defines
   each name in this `using` clause" for about 600 names across 125 files.
   `definition_of` answers that for one name in one file's scope, so the job
   would have been 600 calls and 125 loads; the batch HTML answered all of
   them in one 7 s run, with positions that map back to source offsets.  A
   bulk form (for a file, or a list of files: each import statement's names
   with their defining modules) would have made the server the natural tool
   for this.  The same holds for the body-name question (every name a module
   uses from a given set of modules, record fields marked as fields), which
   needed the highlighting class from the HTML to leave fields out.
+  **Command line comparison**.  The command line was the more efficient loop
   here, for a reason the server cannot change: the edit touched imports in a
   quarter of the library, so the only verdict worth having was the
   whole-library check, and `make check` and `check_project` do the same
   work.  The one place a per-file check would have helped (finding the
   first wrong rewrite) was served as well by the batch log, which stops at
   the first failing module and names the file and line.
