<!-- File: docs/field-reports/2026-12-20-agda-algebras-653.md -->

# 2026-12-20, ualib/agda-algebras: coset identities exported, and a sweep for more

+  **Date**: 2026-12-20.
+  **Harness**: Claude Code 2.1.353.
+  **Model**: Claude Opus 5.5 (Anthropic).
+  **Effort**: xhigh.
+  **Repository**: ualib/agda-algebras.
+  **Issue or pull request**: issue 653, pull request 655.
+  **Tools called**: check_file 9, search_by_type 6, fill_hole 2,
   exports_of 3, get_goal 1, search_by_name 1.

The session moved four identities of an arbitrary group out of `where`
clauses of `Classical.Structures.Group.Cosets` into a new module,
`Classical.Properties.Group`, with every element explicit, proved the coset
lemmas from them with their types unchanged, and swept the other 27 group
modules for `where`-bound identities of the same kind (two more, in
`Congruences`).  The new module is about 50 lines of Agda; everything
checked, and the whole-library check from an empty build added exactly the
one new module to the baseline's `Checking` lines.

+  **Tools used**.  `search_by_type` (six calls, each well under a second)
   was the sweep's first instrument: a fragment such as
   `(g ∙ x) ⁻¹ ∙ (g ∙ y)` or `(x ∙ y ⁻¹) ⁻¹` found every statement of that
   shape in the corpus, the `where`-bound helpers included, which is what
   "does the library already state this identity, under any name" needs;
   it found the right-handed `inv-eq` in `Congruences` and two exported
   synonyms of standard-library lemmas there, which a grep for the
   left-handed text would have missed.  The new module was written as a skeleton with four
   `?` proofs; `check_file` (0.68 s) confirmed that the four statements
   check before the names were put to the user, and `fill_hole` without
   `apply` (0.68 s) showed that the standard library's lemma closes the
   first hole as it stands, through the bundle's `_\\_` unfolding, which
   made the naming question concrete.  `get_goal` gave the second goal in
   0.69 s (lane's first load 648 ms).  Later `check_file` calls on
   `Cosets`, `Congruences`, the barrel and the new module took 0.59 to
   1.37 s.  `exports_of` on module `Coset` (113 ms) gave its true export
   surface, ten names with types, to compare with the old ones.
+  **What worked**.  Hole-first for the statements was the right order: the
   user's decision on names came at a point where the statements were known
   to check and the first proof known to be one line.  `exports_of` is the
   reliable answer to "what does this module export": `search_by_name` on
   `Cosets.Coset.` also listed `Coset._∙_`, `Coset.ε` and `Coset._≈_`, which
   are names the module opens, not exports, and the old `where`-bound
   helpers; only `exports_of` said which ten an importer sees.  Because the
   corpus index had been built at `master`, its types for the four lemmas
   served as the "before" side of the comparison.
+  **What was awkward or missing**.  The "before" side could not come from
   the server itself: `exports_of` on a `git archive` copy of `master` in a
   scratch directory was refused with `rootMismatch`, correctly, and naming
   both roots.  A comparison of a module's surface across two trees is a
   common review question (has any type changed?), and the server has no
   way to answer it for a second root in one call; the session relied on
   the corpus index happening to be at `master`.  The search results'
   listing of opened names as if they were members of the module is easy to
   misread as exports.  The three equational chains were written with
   `Edit` and checked with `check_file`, not entered through `fill_hole`:
   a multi-line `begin … ∎` candidate has to carry its own indentation, and
   the edit-and-check round trip took under a second.  The before-and-after
   timing (`--profile=definitions`, three alternated runs per side, pinned
   to one core) was done with the command line, since the server has no
   profiling tool.
+  **Command line comparison**.  For this work agda-mcp was the more
   efficient loop for the statements and the sweep's searches; nothing on
   the command line answers a type-shaped search over the corpus.  For the
   whole-library gates, the empty-build `Checking` comparison, the timing
   and a check of a downstream library's three importers against the
   branch's interfaces, the command line was the only route.  A module this
   small would have been as quick to batch-check by hand; the gain was in
   knowing early that the statements and the first proof were right.

## After the review

A review of the pull request asked for the module to move into the
structures tree (to `Classical.Structures.Group.Arithmetic`), for the two
lemmas the standard library already proves to be applied from it instead of
restated, and for prose that said more than the code to be corrected.  It
also reported that two of the identities, applied through the setoid's
`sym` at a concrete group, leave `sym`'s elements unsolved.

+  **Tools used**.  `check_file` on the group barrel (3.4 s, twice: after
   the move, and after the restatements were dropped) checked the moved
   module, `Cosets` and `Congruences` in one call.  `exports_of` on module
   `Coset` (712 ms, of which the lane's first load took 678 ms) again gave
   its ten exported names with their types, which matched the signatures
   the move left alone.
+  **What worked**.  Checking the barrel rather than each file was the
   right grain for a rename: one call covered every importer in the tree,
   and its exit 0 was the verdict before the gates ran.
+  **What was awkward or missing**.  The review's concrete-group claim
   could only be reproduced in a copy of the downstream library agda-groups,
   with probe modules there that import the branch; that copy is another
   root, with no registration, so its checks ran from the command line with
   the pinned Agda binary and that copy's library file.  The probes needed
   `--profile=definitions` as well, which the server does not offer.  The
   failing probes' diagnostics (`UnsolvedMetaVariables` at the `sym` in each
   line) were as clear from the command line as a structured answer would
   have been.
+  **Command line comparison**.  For the review round the command line did
   most of the work: the empty-build check, the gates, the downstream
   library's 78 modules, the probes and the timing.  agda-mcp's part was the
   quick verdicts while editing and the export surface, where it remained
   the only tool that answers "what does this module export" directly.
