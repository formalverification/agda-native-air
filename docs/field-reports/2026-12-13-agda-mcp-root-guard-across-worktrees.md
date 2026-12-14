<!-- File: docs/field-reports/2026-12-13-agda-mcp-root-guard-across-worktrees.md -->

# 2026-12-13, a private repository: the root guard across worktrees

+  **Date**: 2026-12-13.
+  **Harness**: Claude Code 2.1.346.
+  **Model**: Claude Opus 5.5 (Anthropic).
+  **Effort**: high.
+  **Repository**: a private repository.
+  **Issue or pull request**: not named.
+  **Tools called**: check_file 2, resolve_name 1.

The session rewired a library's dependencies (a library it had held became a
pinned dependency, read from a copy under `.deps/`) and wrote no Agda; it used
agda-mcp only to confirm that one module of the new layout checks and that a
name in it resolves into the pinned copy, from a fresh worktree and from the
session's own.

+  **Tools used**.  `check_file` on a module of a second, fresh worktree of the
   same repository was refused at once with `rootMismatch`, naming both
   roots and the libraries file that registered the session's worktree.
   `check_file` on the same module in the session's worktree passed (exit 0,
   1.3 s, its interfaces already built), and `resolve_name` on a name the
   module imports (1.3 s, the lane's first load) gave the candidate's
   definition site, which was the file inside the pinned copy, with the
   provenance chain through the module's `open import`.
+  **What worked**.  The refusal is the right answer and says what to do
   (restart the server against the other root); without it the check would
   have reported on the session's tree under the other tree's name.
   `resolve_name`'s definition site was the quickest proof that an import now
   comes from the pinned copy rather than the repository's own `src/`.
+  **What was awkward or missing**.  A task that asks for "one module checked
   through agda-mcp in a fresh worktree" cannot be met from a session
   launched elsewhere: the server has no way to serve a second root for one
   call.  The fresh worktree was checked through agda-mode in batch Emacs
   instead, with that worktree's own wrapper.
+  **Command line comparison**.  For a yes-or-no check of one module the
   command line (`.agda/bin/agda <file>` in each worktree) was as fast and
   reaches any worktree; agda-mcp added the provenance of a name, which the
   command line does not give in one step.
