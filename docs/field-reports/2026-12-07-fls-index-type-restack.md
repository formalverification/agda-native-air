<!-- File: docs/field-reports/2026-12-07-fls-index-type-restack.md -->

# 2026-12-07, fls: an index type replaced by ℕ across a stack of branches

+  **Date**: 2026-12-07.
+  **Harness**: Claude Code 2.1.339.
+  **Model**: Claude Opus 5.5 (Anthropic).
+  **Effort**: not set.
+  **Repository**: IntersectMBO/formal-ledger-specifications.
+  **Issue or pull request**: not named.
+  **Tools called**: none.

The session replaced an abstract index type with ℕ in both eras of the
specification, in its foreign interface and in the test library; rebuilt a
stack of three dependent branches on a moved `master`, replaying the middle
branch commit by commit; reviewed the top branch with a fresh reader and a
mutation probe; and folded the review's fixes into two commits.  Every verdict
came from batch Agda: four whole-project gates (the closure, the 41-module
test library through one aggregator module, and Haskell generation for both
eras), all green with no warning.

+  **Tools used**.  The agda-mcp tools were loaded and none was called.  The
   gates ran agda-native-air's `agda-for-flake.sh` launcher from a detached
   script, one per worktree.  The closure rechecked 228 modules from source
   in about 10 minutes after the rebase onto a `master` that had changed a
   prelude module; 99 in 5 minutes on the next branch, seeded from the first;
   254 and 252 in about 11 minutes on the top branch, whose edits reach the
   library extensions that most modules import.  The test aggregator took 80
   to 90 seconds and the Haskell generation 40 to 70 seconds per era.  The
   mutation probe ran the flake's Agda binary in a scratch copy of the tree
   and its `_build/`: the mutated module and its dependents up to the test
   module rechecked in 9 seconds with the old tests (which passed, so they
   missed the mutation) and 22 seconds with the new ones (which failed, as
   intended).  One library-extension module was checked alone in a dry-run
   directory in a few seconds before the fix went into the tree.
+  **What worked**.  The launcher followed each worktree's own lock file
   without configuration.  The detached gates ran while the review went on,
   and seeding each worktree's `_build/` from the last finished gate kept the
   second branch's closure to 99 modules.
+  **What was awkward or missing**.  `check_project` runs the closure only,
   and these gates also needed the test library (a second `.agda-lib` checked
   against the working copy) and `agda -c --ghc-dont-call-ghc` for the
   foreign interface, so a script was needed anyway, and one script did all
   three stages.  Two of the three branches lived in sibling worktrees, where
   `check_file` resolves modules from the session's directory and reports
   `AmbiguousTopLevelModuleName`, as recorded before.  The scratch copies (the
   mutation probe and the dry run) sit outside any registered project root.
   A gate call that took a project path and a list of stages (closure, a
   dependent library against the working copy, Haskell generation) would
   have replaced the script.
+  **Command line comparison**.  The command line was the more efficient
   loop here.  The edits were mechanical type substitutions with no hole to
   fill, and the verdicts needed whole-project gates on three worktrees and
   two scratch copies, which the server's tools do not cover.  An
   interaction lane on a worktree would also have competed with that
   worktree's running gate for its `_build/`.
