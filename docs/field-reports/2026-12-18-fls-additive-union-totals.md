<!-- File: docs/field-reports/2026-12-18-fls-additive-union-totals.md -->

# 2026-12-18, formal-ledger-specifications: totals of an additive map union

+  **Date**: 2026-12-18.
+  **Harness**: Claude Code 2.1.352.
+  **Model**: Claude Opus 5.5 (Anthropic).
+  **Effort**: not recorded.
+  **Repository**: IntersectMBO/formal-ledger-specifications.
+  **Issue or pull request**: not named.
+  **Tools called**: check_file 23, fill_hole 4, get_goal 1.

The session proved, for every commutative monoid, that the total of an
additive union of two finite maps (agda-sets' `_∪⁺_`) is the monoid product of
the two totals, up to the monoid's own equivalence, and derived the coin form
the ledger needs.  The proof defines the same union as the graph of a total
function on the keys, shows the two agree exactly, and turns every sum over a
map's pairs into a sum over keys, where the split is a list induction.  It was
drafted in a probe module that copied the target module's header, then moved
into the library module: about 170 lines of code in two commits.  The final
gate ran on the command line: the closure (240 modules from source, 10 min
13 s) and the test library against the working copy (42 modules, 76 s), with
no warnings.  A rehearsal in a scratch worktree on another branch, replacing a
183-line special case by a two-line corollary, also ran on the command line.

+  **Tools used**.  `check_file` was the loop: 20 calls, 8 to 10 s each on the
   probe (whose imports were already checked), 27 to 29 s on the library
   module and 10 s on the prelude that imports it.  `fill_hole` 4 times (8 to
   9 s each): one candidate checked and discarded, two applied, one
   `type_error`.  `get_goal` once (8.3 s, of which the lane's first load took
   8.1 s).
+  **What worked**.  The two design risks were settled by one `check_file`
   each before any real proof was written: that a sum over a finite set is
   definitionally a list sum (a `refl` lemma), and that a `with` on the same
   decision reduces a function defined by `with` in the goal (a `refl` after
   the split).  The structured diagnostics named their fixes: `SplitOnAbstract`
   on a `refl` pattern meant implicit map arguments to give explicitly,
   `UnequalTerms` with expected and actual printed showed `to` and `from`
   swapped, and `UnsolvedConstraints` listing a meta "blocked on" a list
   argument under `foldr` meant that argument cannot be inferred and has to be
   named.  `fill_hole` with `apply` on the final equational chain returned
   exactly those constraints when the list argument was left to inference, and
   applied the corrected chain in the next call.
+  **What was awkward or missing**.  An `UnsolvedConstraints` diagnostic
   carries no location; the companion `UnsolvedMetaVariables` one carries the
   range, so read both.  The scratch worktree for the rehearsal was another
   checkout of the same library, which the server refuses by design, so it ran
   on the command line, as did the whole-project gate.  Little use was made of
   the lane: the definitions unfolded predictably, so writing a whole
   definition and checking it beat querying goals.
+  **Command line comparison**.  For drafting, a `check_file` and a command
   line run cost the same (each is a batch Agda run on the same cache); the
   gain was the diagnostics' codes, ranges and metas, read without parsing a
   log, and `fill_hole`'s apply-on-success, which saved hand edits.  For the
   verdicts the command line was the right loop: the change sits under a
   prelude that nearly every module imports, so the useful checks were the
   closure and the test library, run detached from one script.

## Later the same day

The session went on to measure the library module's cold check, speed up its
slowest proof, move lemmas between pull requests, and rebase and re-gate three
stacked branches.  `--profile=definitions` put a quarter of the module's check
in one older lemma.  Moving its `with` into a small eliminator did not help on
its own (the cost moved to the new helper, by the same profile); passing the
maps the proof applies by name, rather than leaving unification to recover
them through the union's definition, did, together with the eliminator.  The
module's cold check went from 28.2 and 28.4 s to 21.9 and 21.7 s (pinned
core).  Morning runs of the same check took twice as long, so a timing is
worth repeating beside its control.

+  **Tools used**.  `check_file` once, on a module in a second worktree of the
   same library.  It failed in 106 ms with `AmbiguousTopLevelModuleName`: the
   server's library registry names the first worktree's library file, the
   project root resolved to the second worktree, and so both copies of the
   module were in scope.
+  **What worked**.  The diagnostic named both files, so the cause was plain
   at once.
+  **What was awkward or missing**.  A session that works across several
   worktrees of one library (a branch stacked on the first, three rebased
   branches, a fix on the base) can use the server for only the worktree its
   registration names.  A registry built from the file's nearest library file,
   or a per-call override, would have kept the loop in the server.
+  **Command line comparison**.  Everything else ran on the command line, for
   reasons beyond the registry: timing needs a pinned core and a memory cap
   (`taskset` inside a systemd scope), profiling needs `--profile=internal`
   and `--profile=definitions`, and the gates were whole closures and the test
   library, run in bounded background services.  The server's `check_file`
   runs Agda with no memory cap, so it is not the tool for a first check of a
   module whose cost is unknown.

## In the evening

A layout-only edit to the same module, kept only where it fell on lines the
branch adds, needed a check of the module and of its one consumer.

+  **Tools used**.  `check_file` twice, in the worktree the registry names:
   the module (28.4 s, green) and the module that imports it (11.6 s,
   green).
+  **What worked**.  Both answers came back with the exit code and no
   diagnostics, which was all the change needed.
+  **What was awkward or missing**.  Nothing new.
+  **Command line comparison**.  Choosing which hunks to keep was a script
   over `git diff -U0`, not Agda work.  For the check itself the server was
   the better tool: the module's cost was known from the earlier timings,
   so the missing memory cap did not matter.
