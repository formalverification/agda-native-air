<!-- File: docs/field-reports/2026-12-22-agda-algebras-654-sealed-move.md -->

# 2026-12-22, agda-algebras: a lemma for moving a product out of a sealed view, and its probes

+  **Date**: 2026-12-22.
+  **Harness**: Claude Code 2.1.355.
+  **Model**: Claude Fable 5.2 (Anthropic).
+  **Effort**: not set.
+  **Repository**: ualib/agda-algebras.
+  **Issue or pull request**: issue 654, pull request 658.
+  **Tools called**: check_file 2.

The session continued the one reported on 2026-12-20, after its review.  It
added two lemmas to one library module, replaced a definition of another by a
library lemma, and corrected prose; it measured five ways of moving a product
between a group and its sealed view, to decide whether the first lemma was
worth adding (34 ms at eight factors by the lemma, against 94 ms for its steps
written out and seconds for two other ways); and it type-checked the examples
of a write-up as scratch modules.  Both library edits were green on their
first check.

+  **Tools used**.  `check_file` on each of the two edited library modules,
   once: 593 ms and 443 ms elapsed, `success: true` both times, the project
   root reported as the worktree's.  Nothing else was called.
+  **What worked**.  For an edit to a module of the library, `check_file` was
   the whole loop: one call, a verdict, and no shell quoting of a path with a
   literate suffix.  The answer's `project.root` settled at a glance that the
   worktree's own files were checked and not the main checkout's.
+  **What was awkward or missing**.  Three kinds of check in this round were
   out of the server's reach, and they were most of the round, as follows:
   +  **Timings**.  Every decision rested on per-definition times
      (`--profile=definitions`) under a heap cap (`+RTS -M4G`), a timeout and
      a pinned core, about fifteen runs.  One run exhausted its heap after
      three and a half minutes, and its profile was lost with it; splitting
      the module by variant found the definition.  A tool that profiled a
      file by definition, with a heap cap and a timeout as arguments, and
      that reported the definitions finished before a failure, would have
      served every one of these runs.
   +  **Modules outside the library that import it**.  The write-up's
      examples and the measurement variants lived in a scratch directory,
      checked with an extra `-i`.  They import the library and a probe
      directory of the same checkout, so they belong to no registered
      library.
   +  **A check that must fail**.  Two scratch modules exist to be refused,
      so that the write-up can quote Agda's error (`UnequalTerms`, with the
      stuck term in it).  `check_file`'s diagnostic, with its code and its
      `involved` terms, is the right shape for that; the modules were in the
      scratch directory, so the command line ran them.
+  **Command line comparison**.  The command line was the more efficient loop
   for the measurements, since the server has no profile and no heap cap, and
   for the scratch modules, since they are outside the project root.  For the
   two edits of library modules the server was at least as fast as the command
   line and its verdict needed no reading of output.
