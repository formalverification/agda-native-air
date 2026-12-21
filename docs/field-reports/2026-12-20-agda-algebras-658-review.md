<!-- File: docs/field-reports/2026-12-20-agda-algebras-658-review.md -->

# 2026-12-20, agda-algebras: reviewing a pull request from disposable worktrees

+  **Date**: 2026-12-20.
+  **Harness**: Claude Code 2.1.353.
+  **Model**: Claude Opus 5.5 (Anthropic).
+  **Effort**: not recorded.
+  **Repository**: ualib/agda-algebras.
+  **Issue or pull request**: pull request 658.
+  **Tools called**: none.

The session reviewed a pull request that adds sealed views (structures whose
operations are behind `opaque`) and a directory of probe modules that time a
comparison at concrete groups.  The review ran in disposable worktrees in the
session's scratch directory: one at the pull request's head, one at `master`
for a paired timing, one for three subagent readers, one at the merge with
another open pull request, and one of a downstream library at its pin.  About
40 batch checks of the session's own (whole-library gates, probe modules,
scratch modules of 10 to 80 lines), and many more by the readers, all ran
through each worktree's own Agda wrapper under a heap cap, a timeout and
`taskset`.  The review was posted with twelve inline comments.

+  **Tools used**.  None.  The agda-mcp server was connected, but it serves
   the directory the session was launched in, the main checkout, and every
   file the review checked was in another tree: a file there is refused with
   `rootMismatch` by design.  The review's prompt said so in advance and
   prescribed the batch Agda of the worktree, so no call was attempted.
+  **What worked**.  Nothing of the server's was exercised.  The batch loop
   served this work well: almost every check was a timing, read from
   `--profile=definitions`, and a timing wants a cold process pinned to one
   core, a removed interface and a heap cap, which the command line gives
   directly.
+  **What was awkward or missing**.  Two things would have let the server
   take part.  The first is a way to serve a second root in one session (a
   root per call, or a server started for a named worktree), so that a
   review in a disposable worktree can use the knowledge tools (`type_of`,
   `definition_of`, `exports_of`) on the tree it reviews; here, finding the
   library lemmas that a new definition restated (`≅-mkAlgebra`,
   `⊧-I-invar`, `comm-hom-term`) was done by grep and by a scratch module
   that applied each one.  The second is a profile tool: every question of
   this review was "how long does this definition take", which no tool
   answers.
+  **Command line comparison**.  The command line was the right loop for this
   work, and not only because of the root: the review measured times, ran
   paired builds of two trees in one sitting, checked a downstream library
   against a worktree through its own shell, and ran one module with a flag
   in its pragma against a copy without it.  A server with a second root
   would still have helped the hunt for copies of library lemmas, which a
   reader did by grep and by scratch modules.
