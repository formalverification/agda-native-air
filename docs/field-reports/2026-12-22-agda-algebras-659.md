<!-- File: docs/field-reports/2026-12-22-agda-algebras-659.md -->

# 2026-12-22, agda-algebras: normal subgroups moved across a sealed view

+  **Date**: 2026-12-22.
+  **Harness**: Claude Code 2.1.357.
+  **Model**: Claude Opus 5.5 (Anthropic).
+  **Effort**: high.
+  **Repository**: ualib/agda-algebras.
+  **Issue or pull request**: issue 659, pull request 666.
+  **Tools called**: check_file 7, type_of 7, normalize 5.

The session added a module of 60 short lemmas, `Classical.Sealed.GroupTheory`,
that move conjugation, normality, normal subgroups and the rest of a group
library's group theory between a group and its "sealed view" (the same group
with its operations behind `opaque`), and two probe modules that time each
lemma's use at a concrete group with `--profile=definitions`.  Every lemma
checked on its first `check_file`; the work was in reading the library's
definitions for what they are built from, in measuring where the lemmas should
live, and in the probes, which the command line had to check.

+  **Tools used**.  `type_of` in the scope of a module that imports the
   definitions, on names of parameterized modules opened without arguments
   (`Conjugate.IsNormal`, `MinimalNormal.IsNormalSubgroup`,
   `GroupCongruences.NormalSubgroup`, `Conjugate.conj`), each answered in
   2 ms after a 615 ms first load; it gave the order and visibility of the
   module parameters (`(𝒢 : Group α ρ) (ℓ₀ : Level) (N : Pred … ) → Type …`),
   which the lemmas' statements had to follow.  `check_file` on the new
   module after each section: 0.7 to 3.0 s, `success: true` on the first try
   every time.  `normalize` to read entries of a Cayley table (which pair of
   elements of S₃ does not commute), 2 to 9 ms.
+  **What worked**.  `type_of` replaced reading three modules' headers for
   the exact parameter list, including a level parameter that the record's
   predicates depend on.  `check_file` was as fast as the command line on
   warm interfaces, and its structured verdict needed no log reading.
   `normalize` with a continuation (`λ (f : Fin 6 → Fin 6 → Fin 6) → f (1F ·
   3F) (3F · 1F)`, answered `λ f → f 4F 5F`) read two table entries at once.
+  **What was awkward or missing**.  `type_of` printed the level of
   `IsNormalSubgroup`'s predicate as an unreduced application of private
   definitions of two other modules (`Sublattice.L (GroupSublattice.𝑮 𝒢 ℓ₀)
   ℓ₀`), and `normalize` could not reach them (`NotInScope`), so a `grep` of
   the source found that it is `α ⊔ ℓ₀`; a way to normalize the levels in a
   type would have answered it.  A tuple sent to `normalize`,
   `(1F · 2F , 2F · 1F , … , ε)`, came back as `0F , _49`, with no error
   saying that the expression had left a metavariable; the continuation form
   above was the workaround.  A name the file reaches only through a private
   module alias (`Polymorphic.Group-Op`) answered `NotInScope`, with the right
   suggestion.  The probes are plain modules outside the library's include
   path, checked under a heap cap and a timeout with `--profile=definitions`,
   which `check_file` offers none of, so every probe check and every timed
   run (the placements, the probes) went through the command line.  Switching between the two also
   cost: a batch run with `--profile=definitions` after `check_file` rechecked
   dependencies (its profile listed rows of unrelated modules, 3.8 s of
   "Miscellaneous"), so the interfaces each writes are not reused by the
   other.
+  **Command line comparison**.  For the library module, `check_file` was
   the better loop: no slower, and the verdict is structured.  For the
   probes the command line was the only loop, since a probe's result is its
   profile and its check needs a heap cap; an include-path option, an RTS
   heap cap and a profile option on `check_file` would let the server take
   that loop too.  The lemmas were short enough that holes were never needed:
   each section was written whole and checked at once.
