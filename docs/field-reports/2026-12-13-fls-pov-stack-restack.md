<!-- File: docs/field-reports/2026-12-13-fls-pov-stack-restack.md -->

# 2026-12-13, restacking the fls preservation-of-value proofs onto a changed rule

+  **Date**: 2026-12-13.
+  **Harness**: Claude Code 2.1.346.
+  **Model**: Claude Opus 5.5 (Anthropic).
+  **Effort**: not recorded.
+  **Repository**: IntersectMBO/formal-ledger-specifications.
+  **Issue or pull request**: not named.
+  **Tools called**: none.

The session rebased a stack of three proof branches onto a master whose
Dijkstra transaction rule had changed its phase-2-invalid branch (it now adds
a collateral return and charges a fee computed by truncated subtraction).  The
rebase had no textual conflicts; one proof broke.  The session repaired it by
porting the matching Conway lemmas, lifted two `where`-bound helpers out of an
opaque definition so that a lemma could name them, folded each repair into the
commit that introduced its module, and gated every branch: the whole import
closure, a throwaway wiring module that re-elaborates the headline theorem,
and the 41-module test library against the top branch.  All passed, except
that the test library failed on master itself, from an unrelated rename that
no CI job builds; a one-line repair on a scratch copy made it pass.

+  **Tools used**.  None.  Every check ran through agda-native-air's
   `agda-for-flake.sh` launcher, from each branch's own worktree: the first
   check after the rebase took 3 min 14 s and stopped at the broken proof
   (54 modules from source); each repaired module then checked in one or two
   batch runs, the two failures being `NotInScope` for an unimported name.
   The three closures ran in parallel in 18 to 23 minutes (221, 282 and 283
   modules, no warnings), and each wiring module in seconds.
+  **What worked**.  The launcher, in three worktrees at once, each with its
   own `_build/`.
+  **What was awkward or missing**.  The session's working directory was the
   main checkout, and every file it edited lived in a sibling worktree.  The
   project's own notes record that `check_file` on a sibling's file resolves
   the module from both source trees (`AmbiguousTopLevelModuleName`) and that
   the lane tools load a sibling with the session's Agda, so the session did
   not try agda-mcp; it did not retest either claim.  A batch tool that runs
   in the file's own project root would have made agda-mcp usable here.  The
   launcher refused a scratch copy of the test library with no `flake.nix`
   above it (exit 69); the flake's binary, run directly, served.
+  **Command line comparison**.  The command line was the efficient loop for
   this work.  The repairs were ports of proofs that already existed for the
   older era, so there were no goals to explore and no holes to fill; the
   time went into rechecking import closures from source, which
   `check_project` would have spent the same way.

## Continued, 2026-12-14: a guard added by another branch

Another session's pull request guarded the rule's value-conservation premises
with the transaction's validity flag, and left in its description a proposed
repair for the stack, written from reading alone.  This session rehearsed the
rebase onto that pull request in a detached worktree of the main repository,
applied the proposal, and gated the result; the proposal held except for one
proof it had not foreseen.

+  **Tools used**.  None, again; the edited files were again in sibling
   worktrees.  The rebase had one conflict, at the line where the other
   branch added the flag to a hypothesis that this stack removes; a script
   resolved it.  The first batch check of the proposal stopped at
   `IllTypedPatternAfterWithAbstraction`: a lemma that rewrites by the flag
   bound its step derivation with an as-pattern, and once a premise inside
   that derivation mentioned the flag, the rewrite made the as-pattern
   ill-typed.  Moving the rewrite into a `where`-bound helper that takes the
   derivation without naming it passed on the next run.  The closures then
   rechecked 45, 45 and 246 modules with no warnings, and the test library's
   41 modules checked in one aggregated run.
+  **What worked**.  The launcher accepted the detached worktree, where it had
   refused the plain scratch copy the day before, so the whole rehearsal,
   closure included, ran outside the branches' own worktrees.
+  **What was awkward or missing**.  Nothing new beyond the sibling-worktree
   limit above.  Agda's own hint at the error ("perhaps you can replace it by
   `_`?") pointed at the right pattern.
+  **Command line comparison**.  The command line was again the efficient
   loop.  The break showed only when the whole lemma was checked, and a goal
   display at a hole would not have revealed it earlier; `check_file` would
   have reported the same error from the same batch run.
