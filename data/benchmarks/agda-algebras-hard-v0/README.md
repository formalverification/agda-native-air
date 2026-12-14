# The agda-algebras hard tier (v0)

File: `data/benchmarks/agda-algebras-hard-v0/README.md`

This directory is half of the hard tier of issue [#189]: eight statements in
group theory and universal algebra, posed by William DeMeo on the issue (rows 10
to 18 of the two "Statements" comments, less row 15, dropped below) in
agda-algebras' vocabulary (`Classical.Structures.Group`, and for row 18
`Setoid.Homomorphisms`): problem 2 of the 2000 Nov 10 exam and the lemmas that
follow it.  The other six, posed in the standard library's vocabulary, are in
`../agda-stdlib-hard-v0/`.  The two halves share their conventions, the rules
for their golds, and the method of their novelty check; `../README.md` records
those under "Hard tiers: conventions, golds, and the novelty check", and this
file holds what is particular to these rows.  Row numbers are the issue's.

## The rows

| #  | id                                          | difficulty    | novelty               | gold   |
|----|---------------------------------------------|---------------|-----------------------|--------|
| 10 | `hard-group-intersection-normal-in-subgroup`| compositional | absent                | in     |
| 11 | `hard-group-second-iso-cosets-agree`        | non-obvious   | absent                | in     |
| 12 | `hard-group-second-iso-cosets-onto`         | non-obvious   | absent                | in     |
| 13 | `hard-group-normal-product-is-join`         | non-obvious   | partly on disk        | in     |
| 14 | `hard-group-kernel-normal-subgroup`         | non-obvious   | partly on disk        | in     |
| 16 | `hard-group-third-iso-cosets-descend`       | compositional | partly on disk        | in     |
| 17 | `hard-group-correspondence-over-N`          | compositional | absent                | in     |
| 18 | `hard-algebra-kernel-of-injective-composite`| compositional | absent                | in     |

The rows carry `source: "agda-algebras"` and the tag `stratum:novel`, so every
report counts them as `agda-algebras/novel`, and a subject is given the
agda-algebras corpus.  Each directory has its own `.agda-lib`, as in
`agda-algebras-v0`, since the twin modules share names.  Rows 11, 12, and 14
define predicates and abbreviations before the hole (`H∩K` and its subgroup
proof, `Ker`, and the private `𝑮`, `G`, `h`), which the judge freezes as text
with the rest of the obligation outside the holed definition.

The fixtures' headers carry no `Source:` or `Strategy:` line (issue [#219]):
a subject's work file is a byte-for-byte copy of its obligation, and those
lines named helpful lemmas and sketched the proof.  Each row's proof, in
brief, is under "The golds"; its source, as its header named it, is as
follows:

+  **10**.  Group theory qualifying exam 2000 Nov 10, problem 2
   (`Classical.Structures.Group`).
+  **11**.  The same problem, `HK/K ≅ H/(H∩K)` as the coset spaces
   (`Classical.Structures.Group`).
+  **12**.  The same problem, `HK/K ≅ H/(H∩K)` as the coset spaces
   (`Classical.Structures.Group`).
+  **13**.  `Classical.Structures.Group` (`Complexes`, `Conjugation`;
   `NormalSubgroupLattice` has meets and no join).
+  **14**.  `Classical.Structures.Group` with `Setoid.Homomorphisms` (kernels
   exist only as congruences, `Setoid.Homomorphisms.Kernels`).
+  **16**.  Group theory qualifying exams, the third isomorphism theorem in the
   setoid discipline (`Classical.Structures.Group.Cosets`).
+  **17**.  Group theory qualifying exams, the correspondence theorem in the
   setoid discipline (`Classical.Structures.Group.Cosets`).
+  **18**.  `Setoid.Homomorphisms.Kernels` with `Setoid.Congruences.Lattice`
   (the congruence order `_≑_`); `Setoid.Homomorphisms.Properties` has
   `⊙-hom`.

## The golds

Every row's gold is in: each checks under the judge's invocation with
`--safe`, and its definition elaborates to the obligation's statement.  They
were written by Claude on 2026-09-27 and await William DeMeo's review.  The
proofs, in brief, are as follows:

+  **10**.  `H`'s closure gives `(h ∙ x) ∙ h ⁻¹ ∈ H`, and the `K` half is the
   hypothesis `K-normal h x∈K` itself.
+  **11**.  Forward is `proj₂`; backward pairs `h₁ ⁻¹ ∙ h₂ ∈ H`, by closure,
   with the `K` membership.  `K-normal` is not used.
+  **12**.  Split `x ≈ h ∙ k` and take `h`: `x ⁻¹ ∙ h ≈ (h ∙ k) ⁻¹ ∙ h ≈ k ⁻¹ ∙
   h ⁻¹ ∙ h ≈ k ⁻¹ ∈ K`, by the standard library's `⁻¹-anti-homo-∙` and
   `//-rightDividesˡ` at `⟨ 𝒢 ⟩ᵍᵖ`, and `K`'s `respects`.
+  **13**.  A conjugate of `x ≈ n ∙ m` is `n ^ g ∙ m ^ g` (`conj-cong`,
   `conj-∙-hom`), with its factors in `N` and `M` by normality; the
   containments are `mem-∙ᶜˡ` and `mem-∙ᶜʳ` at `ε`, and leastness is `∙ᶜ-mono`
   then `subgroup-∙ᶜ-idem`.  The statement does not ask that `N ∙ᶜ M` be a
   subgroup, which "join" presumes (`Complements.normal-∙ᶜ-isSubgroup` has it).
+  **14**.  The homomorphism's `compatible` field restated at `∙`, `ε`, and
   `⁻¹` (agda-algebras has no curried laws for groups), then `mkIsSubgroup`, a
   four-step conjugation chain for normality, and `inverseˡ-unique` with
   `⁻¹-injective` for the coset equivalence.
+  **16**.  The first conjunct is `N⊆M` itself; the second is the chain `x' ∼ᴹ
   x ∼ᴹ y ∼ᴹ y'` in `Coset.cosetSetoid`.  Neither normality hypothesis is used.
+  **17**.  `y ≈ x ∙ (x ⁻¹ ∙ y)` (`\\-leftDividesˡ`) carries `x ∈ H` to `y ∈
   H`; conversely `ε ∼ n` for `n ∈ N` by closure, and `ε ∈ H`.
+  **18**.  `g-inj , Func.cong (proj₁ g)`: since `⊙-hom f g` computes to `proj₁
   g ⊙ proj₁ f`, the two containments are `g`'s injectivity and `g`'s
   congruence.

Rows 10, 11, and 18 are one line each given the library, which bears on their
difficulty labels (kept as posed) rather than on their novelty.

## Dropped rows

Row 15, `hard-group-commutator-subgroup`, was dropped on 2026-09-27 because it
is not provable as posed.  Its `Derived` is `Sg 𝑮 Commutators`, and
agda-algebras' `Sg` (`Setoid.Subalgebras.Subuniverses`) is generated by `var`
and `app` alone: it is closed under the operations but not under `≈`.  So a
conjugate `(g ∙ x) ∙ g ⁻¹` is in `Derived` only if it is itself a commutator up
to `≈` (then `var`), or if `g ∙ x` and `g ⁻¹` are both in `Derived` (then
`app`).  Take a group whose derived subgroup has an element that is not a
commutator (the smallest such groups have order 96), represented on a carrier
of group terms with `≈` the equality of their values.  A product `x` of two
commutators whose value is not a commutator is in `Derived`, and conjugating it
by a generator `g` whose value is outside the derived subgroup leaves
`Derived`, so the normality conjunct fails.  The second conjunct is provable,
since `(x ∙ y) ⁻¹ ∙ (y ∙ x) ≈ [ y ⁻¹ ⸴ x ⁻¹ ]`, which `var` accepts.  The
smallest repair is to close `Derived` under `≈`, as `Derived z = Σ[ w ∈ G ] (w
∈ Sg 𝑮 Commutators × z ≈ w)`; normality then follows by induction on `Sg`,
with conjugation's homomorphism laws.  The files are in the history (commit
`10bba55`), and the row's searches stay below as the record of the check.

## The novelty check

The four searches and the four verdicts are defined in `../README.md`.  These
rows are posed in agda-algebras' vocabulary, and the standard library has no
subgroup, coset, kernel, centralizer, or conjugation name at all (its corpus,
searched by name), so for them the standard library was checked by name only.
agda-algebras states many things twice, in `Legacy.Base` and in `Setoid`;
`Legacy` has no group theory, so the twin applies only to row 18, which neither
side has.

| #  | verdict | nearest on disk, and why it is not the statement |
|----|---------|---------------------------------------------------|
| 10 | absent | `MinimalNormal.∩-isNormalSubgroup` is two normal subgroups' intersection, normal in `G`; here `H` is not normal and normality is relative to `H`.  By the definition of `IsNormal`, the second conjunct is the hypothesis `K-normal h x∈K` itself. |
| 11 | absent | No lemma relates the cosets of two subgroups; the nearest are the coset relation's laws (`Cosets.Coset`) and Dedekind's rule (`Dedekind.dedekindˡ`). |
| 12 | absent | The nearest is the step `anti` in `Complements.Factors-sym` (from `x ⁻¹ ≈ p ∙ q`, `x ≈ q ⁻¹ ∙ p ⁻¹`), a piece of the computation. |
| 13 | partly on disk | The containments are `Complements.mem-∙ᶜˡ` and `mem-∙ᶜʳ`; leastness is `Complexes.∙ᶜ-mono` then `subgroup-∙ᶜ-idem`, the body of `Complements.Factors-least`; normality of `N ∙ᶜ M` is absent.  `NormalSubgroupLattice` does have a join, `_∨ⁿ_`, but it is the congruence join carried across, not the complex product, and its leastness ranges over normal subgroups only. |
| 14 | partly on disk | The subgroup and normality conjuncts are `GroupCongruences.ConNormal.IdentityClass-isSubgroup` and `IdentityClass-normal` at the kernel congruence `kercon`, once `Ker` is identified with the identity class through `h ε ≈ εᴴ`; the coset conjunct is absent. |
| 15 | absent; dropped | `Commutator` has element-level lemmas only, and `NormalClosure` closes one element of a finite group; nothing generates a subgroup from commutators or proves one normal. |
| 16 | partly on disk | The first conjunct is the inclusion `N⊆M` itself (the coset relation is `x ⁻¹ ∙ y ∈ N`), as `FLRP.Bridge`'s `reflx` shows for `H ⊆ K` at level zero; the second is `Coset.∼-sym` and `∼-trans` around it. |
| 17 | absent | `FLRP.Bridge.H⊆Kθ` has the step `ε ∼ h` from `h ∈ H` that the second half turns on; nothing states the correspondence. |
| 18 | absent | No lemma on disk concerns the kernel of a composite; the pieces are `Setoid.Congruences.Lattice.⊆-antisym` and the definition of `kercon`, and the nearest statement about kernels and injectivity is `Subdirect.Irreducible.injective↔0kernel`. |

Summary: rows 10, 11, 12, 15, 17, and 18 are absent; rows 13, 14, and 16 are
partly on disk.  Row 15 is dropped, as not provable as posed.

## At agda-algebras v3.0.0

The tier was posed, and its novelty checked, at agda-algebras `4662373d`.
Since issue [#393] it is checked at the release v3.0.0 (`a986958a`), and all
eight rows are kept, none repaired or replaced: each obligation checks to its
one open hole and nothing else, and each gold checks, with no warning
(`../README.md`, "The agda-algebras tiers at v3.0.0", has the decision to keep
the tier in place).  The novelty check was repeated for the agda-algebras
half on 2026-12-13, and no verdict moved, as follows:

+  **What could move a verdict**.  Only a name the release added: the
   release deleted 73 modules and added 9, and by corpus v0.2 against v0.1
   it holds 484 names v0.1 did not.  Those in group theory are the center
   of a nonabelian simple group and its lemmas (`Simple.S.center`,
   `center-isNormalSubgroup`, `center-trivial`) and records of the coset
   action (`IndexAction.ActionKernel`); those in universal algebra are the
   direct decompositions (`Setoid.Decompositions`), permutability
   (`Setoid.Congruences.Permutability`), the first isomorphism theorem, and
   the inverse image of a congruence (`Kernels.pullbackCon`, a definition
   with no lemma about a composite).  None states or implies a row.
+  **The `grep` over the release's sources**, with each row's terms as
   below: rows 11, 12, and 14 find no file, as before; rows 13, 16, and 17
   find the files they found before less the FLRP ones, which the release
   deleted; row 10 finds four of its five
   files, all but `FLRP.Parachute.Basic`; row 18 finds, beside
   `Setoid.Homomorphisms.Properties` and
   `Setoid.Subalgebras.Subdirect.Irreducible`, the new
   `Setoid.Decompositions.FactorPairs` and `Setoid.Decompositions.Products`,
   whose kernels are those of an isomorphism's coordinate maps
   (`≅×-kerˡ`, `≅×-kerʳ`), not of a composite with an injective map.
+  **The conjunctive search over corpus v0.2**, with each row's fragments
   as below, matched as case-insensitive substrings of a row's printed
   type: every count is at or below v0.1's under the same match, and no
   hit is new (every v0.2 hit is a v0.1 hit by name).  That match
   approximates the server's, so its counts over v0.1 differ from those
   recorded below (15 against 18 for row 10's first search, for example);
   the comparison is between the two corpora under one match.
+  **The nearest lemmas**.  The table above cites two FLRP lemmas,
   `FLRP.Bridge`'s `reflx` (row 16) and `H⊆Kθ` (row 17), which are no
   longer on disk.  Neither verdict rested on them: row 16's first conjunct
   is the inclusion `N⊆M` itself, and row 17 is absent with its nearest
   lemma gone.  Every other lemma the table cites is at the release.

## The searches, row by row

Counts are hits, from the runs of 2026-09-26.

### 10. `hard-group-intersection-normal-in-subgroup`

+  agda-algebras corpus: `search_by_type` on the statement, `Conjugate.IsNormal`
   113, `∩` 39; on the conclusion, `IsNormal` 193, `∩` 39; `search_by_name`, `∩`
   6, `meet` 336, `intersect` 6, `inter` 515, `normal-in` 6, `rel-normal` 0,
   `relative` 0; conjunctive, `IsNormal` with `∩` 18; `IsNormal` with
   `IsSubgroup` with `Relation.Unary.∩` 13; `IsNormal` with `IsSubgroup` with
   `×` 1.
+  `grep` over the agda-algebras sources for `IsNormal`, `∩`, `IsSubgroup`
   together: 5 files, `MinimalNormal` (`∩-isNormalSubgroup`),
   `MinimalNormalDescent`, `Complements`, `NormalSubgroupLattice`,
   `FLRP.Parachute.Basic`.

### 11. `hard-group-second-iso-cosets-agree`

+  agda-algebras corpus: `search_by_type` on the statement, `Coset.∼` 25,
   `Complex.∙ᶜ` 32; on the conclusion, `Coset.∼` 25; `search_by_name`, `second`
   0, `2nd` 0, `iso` 355, `diamond` 0, `cosets` 24, `∼` 78; conjunctive,
   `Coset.∼` with `∩` 0; `Coset.∼` with `×` 0; `Coset.∼` with `Coset.∼` 26.
+  `grep` over the agda-algebras sources for `Coset`, `∩`, `∙ᶜ` together: 0
   files.

### 12. `hard-group-second-iso-cosets-onto`

+  agda-algebras corpus: `search_by_type` on the statement, `Complex.∙ᶜ` 32,
   `Coset.∼` 25; on the conclusion, `Coset.∼` 25, `Σ` 2000; `search_by_name`,
   `second` 0, `onto` 18, `surj` 80, `∙ᶜ` 13, `coset` 66, `complex` 66;
   conjunctive, `Complex.∙ᶜ` with `Coset.∼` 0; `Complex.∙ᶜ` with `Σ` 2.
+  `grep` over the agda-algebras sources for `∙ᶜ`, `Coset`, `Σ` together: 0
   files.

### 13. `hard-group-normal-product-is-join`

+  agda-algebras corpus: `search_by_type` on the statement, `Complex.∙ᶜ` 32,
   `Conjugate.IsNormal` 113; on the conclusion, `IsNormal` 193, `⊆` 1007;
   `search_by_name`, `join` 400, `sup` 14, `∨` 298, `lub` 0, `normal-∙ᶜ` 2,
   `∙ᶜ-is` 2, `product` 292; conjunctive, `Complex.∙ᶜ` with `IsNormal` 5;
   `Complex.∙ᶜ` with `⊆` with `IsSubgroup` 25.
+  `grep` over the agda-algebras sources for `∙ᶜ`, `IsNormal`, `⊆` together: 2
   files, `Complements` and `FLRP.Parachute.Basic`.

### 14. `hard-group-kernel-normal-subgroup`

+  agda-algebras corpus: `search_by_type` on the statement, `hom` 1022,
   `Conjugate.IsNormal` 113; on the conclusion, `IsNormal` 193, `IsSubgroup`
   1169; `search_by_name`, `ker` 122, `kernel` 76, `NormalCon` 19, `ConNormal`
   15, `fiber` 1, `fibre` 0; conjunctive, `hom` with `IsNormal` 0; `kercon` with
   `IsNormal` 0; `hom` with `IsSubgroup` 3; `Group-Op.ε` with `hom` 1.
+  `grep` over the agda-algebras sources for `IsNormal`, `hom`, `ker` together:
   0 files.

### 15. `hard-group-commutator-subgroup` (dropped)

+  agda-algebras corpus: `search_by_type` on the statement, `Commutator.[` 7,
   `Sg` 931; on the conclusion, `IsNormal` 193, `Sg` 931; `search_by_name`,
   `derived` 6, `commutator` 12, `abelianiz` 0, `abelianis` 0, `G′` 0, `G'` 1,
   `NormalClosure` 32; conjunctive, `Commutator.[` with `Sg` 0; `Commutator.[`
   with `IsNormal` 0; `Sg` with `IsNormal` 0.
+  `grep` over the agda-algebras sources for `[_⸴_]`, `Sg` together: 0 files.
+  `grep` over the agda-algebras sources for `Sg`, `IsNormal` together: 0 files.

### 16. `hard-group-third-iso-cosets-descend`

+  agda-algebras corpus: `search_by_type` on the statement, `Coset.∼` 25, `⊆`
   1007; on the conclusion, `Coset.∼` 25; `search_by_name`, `third` 0, `3rd` 0,
   `descend` 3, `quot` 73, `∼-resp` 2, `∼-cong` 1; conjunctive, `Coset.∼` with
   `⊆` 0; `Coset.∼` with `IsNormal` with `⊆` 0.
+  `grep` over the agda-algebras sources for `Coset`, `⊆`, `IsNormal` together:
   1 file, `Congruences`.

### 17. `hard-group-correspondence-over-N`

+  agda-algebras corpus: `search_by_type` on the statement, `Respects` 177,
   `Coset.∼` 25; on the conclusion, `Respects` 177, `⊆` 1007; `search_by_name`,
   `correspond` 0, `respects` 40, `Respects` 40, `lift` 223, `over` 323;
   conjunctive, `Respects` with `Coset.∼` 1; `Respects` with `IsSubgroup` 38;
   `Respects` with `IsNormal` 1.
+  `grep` over the agda-algebras sources for `Respects`, `Coset`, `⊆` together:
   3 files, `Congruences`, `FLRP.Bridge`, `FLRP.KurzweilNetter.Interval`.

### 18. `hard-algebra-kernel-of-injective-composite`

+  agda-algebras corpus: `search_by_type` on the statement, `kercon` 39,
   `Lattice._≑_` 6, `⊙-hom` 1; on the conclusion, `Lattice._≑_` 6, `kercon` 39;
   `search_by_name`, `kercon` 7, `ker-` 9, `-ker` 9, `⊙` 9, `≑` 299, `comp` 506,
   `inj` 187; conjunctive, `kercon` with `⊙-hom` 0; `kercon` with `IsInjective`
   8; `Lattice._≑_` with `kercon` 0; `kercon` with `≑` 0.
+  `grep` over the agda-algebras sources for `kercon`, `⊙-hom` together: 1 file,
   `Setoid.Homomorphisms.Properties` (`Cg⊆ker`, not a composite).
+  `grep` over the agda-algebras sources for `kercon`, `IsInjective`, `≑`
   together: 1 file, `Setoid.Subalgebras.Subdirect.Irreducible`.

[#189]: https://github.com/formalverification/agda-native-air/issues/189
[#219]: https://github.com/formalverification/agda-native-air/issues/219
[#393]: https://github.com/formalverification/agda-native-air/issues/393
