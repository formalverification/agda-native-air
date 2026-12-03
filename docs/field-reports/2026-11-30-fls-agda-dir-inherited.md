<!-- File: docs/field-reports/2026-11-30-fls-agda-dir-inherited.md -->

# 2026-11-30, formal-ledger-specifications: an inherited AGDA_DIR, fixed, then a hole-driven proof

+  **Date**: 2026-11-30.
+  **Harness**: Claude Code 2.1.333.
+  **Model**: Claude Opus 5.5 (Anthropic).
+  **Effort**: max.
+  **Repository**: IntersectMBO/formal-ledger-specifications.
+  **Issue or pull request**: not named.
+  **Tools called**: check_file 15, fill_hole 10, type_of 4, get_goal 3.

The session reviewed an open pull request in the Conway ledger specification:
it rebased the branch in a scratch worktree, typechecked the whole closure and
the separate test library against it, and settled one design question (whether
a new relation on values can be decided by instance search) with four small
probe modules and a patched copy of two modules.  Every verdict came from the
command line, because both agda-mcp calls failed at load with
`LibraryError` on every library the project depends on.

+  **Tools used**.  `type_of` on a module of the specification (load failed
   in 52 ms, answer in 188 ms) and `check_file` on the same module (77 ms,
   exit 42).  Both named the registry they read:
   `agda-native-air/main/agda/libraries`, which lists agda-dojang,
   standard-library-2.4 and agda-algebras, so the project's
   standard-library-classes, standard-library-meta, abstract-set-theory and
   iog-prelude were "not found".
+  **What worked**.  The failure was fast and its message named the exact file
   it had read, which made the cause findable.  Project-root detection was
   right (`rootSource: nearest-agda-lib`, the session's worktree).  The
   project's registration is also right: `run-server.sh` with
   `--agda-bin agda-for-flake.sh` and `AGDA_FLAKE_ATTR=fls-agdaWithPackages`,
   linked into the worktree.
+  **What was awkward or missing**.  The cause, verified by reading
   `/proc/<pid>/environ` of the five running agda-mcp processes: each has
   `AGDA_DIR=<this repository's main checkout>/agda`, which the devShell's
   shellHook exports and `run-server.sh` therefore passes on.
   `agda-for-flake.sh` then execs the project's own `agdaWithPackages`, and
   since that project's agda.nix update of 2026-11-24 its wrapper reads
   `export AGDA_DIR=${AGDA_DIR-<store>/agda-dir}`: it uses its own registry
   only when `AGDA_DIR` is unset, so the inherited value wins and the
   project's libraries disappear.  The same `agdaWithPackages` binary run from
   a shell without `AGDA_DIR` checked everything.  A Codex session on the same
   project hit this on 2026-11-24 and recorded only "a registry missing the
   ledger libraries".  Suggested fix: `agda-for-flake.sh` unsets `AGDA_DIR`
   before it execs the project's Agda, whose registry is baked into the
   wrapper.  An empty value set through the registration's `env` would not
   work, because `${AGDA_DIR-…}` keeps a set-but-empty variable.  Every
   project whose flake wrapper defers to `AGDA_DIR` is exposed the same way.
+  **Command line comparison**.  For the batch verdicts the command line lost
   nothing: with the build cache seeded from the worktree, the closure checked
   111 modules from source in 6 min 42 s and the test library's 50 modules in
   2 min 25 s, and each probe module checked in about a minute.  The lane
   would have answered the design question faster: one `type_of` of a
   decision procedure, under a second on a loaded module, against a probe
   module written, checked and read back.  The cost of the outage here was a
   few minutes, but a hole-driven session on this project would get nothing
   from the server until the launcher is fixed.

## After the fix

The launcher fix (#395) merged during the session, and fast-forwarding the
main checkout made it live at the next call, with no restart.  The rest of the
session used agda-mcp to add a field to a transaction record, extend three
rules and their conformance copies, and finish a preservation proof that needed
one new lemma, drafted hole by hole.

+  **Tools used**.  `check_file` after each file's edit (11 calls, 11 to 23 s
   each on a warm cache); `get_goal` on each of three holes (11 s each, the
   lane reloading the module); `fill_hole` 10 times, three of them accepted with
   `apply: true`; `type_of` twice, to confirm the lane loaded.
+  **What worked**.  `fill_hole`'s errors named the cause each time: a
   dependent `maybe` whose motive was left unsolved, a map that could not be
   inferred under `toSet`, a section whose meta depended on the section's own
   variable.  Each led to a one-line change of the candidate or a small helper
   lemma.  `apply: true` kept accepted fills in the file, so the next
   `get_goal` saw them.
+  **What was awkward or missing**.  Two `fill_hole` calls took 136 s and
   133 s and then failed with `InversionDepthReached`, unification having run
   through an unfolded list model.  While such a call runs in the background,
   the file is the tool's, and the session cannot edit it until the check ends
   or is stopped.  At a parameterized module's top level, `type_of` takes the
   module's parameters as explicit arguments and cannot find its instances, so
   an expression that decides inside the module answers `InstanceNoCandidate`
   there; the answer's `scope: toplevel` is the only clue, and a hint in the
   error that the module's own instances are out of scope would prevent the
   misreading.  The project's test library still cannot be
   loaded (its libraries file lacks the project itself), so its gate ran from
   the command line.
+  **Command line comparison**.  For drafting the lemma, agda-mcp was the
   faster loop: ten candidates, each answered with a precise diagnostic, and
   no scratch copies to manage.  The two slow calls cost what the same check
   costs from the command line.  For the whole closure and the test library,
   the command line remained the tool: 92 modules in 4 minutes, then 50 test
   modules in 1.5 minutes.

## After the pull request opened

The proof's branch then moved to a worktree of its own, beside the session's.
Its last two changes were checked from the command line: an example in the
project's test library, which the server cannot load, and a refactor that moved
five general lemmas out of the proof module into the project's extensions of
its dependency libraries, renamed in the standard library's style.  A probe at
the end measured what the server does with a sibling worktree.

+  **Tools used**.  `check_file` once and `type_of` once, on a small module of
   the sibling worktree, after the work was done.
+  **What worked**.  The lane served the sibling: it spawned a second lane for
   that worktree's root, loaded the module in 717 ms, and answered in 853 ms.
+  **What was awkward or missing**.  `check_file` failed in 86 ms with
   `AmbiguousTopLevelModuleName`, naming the module's file in both worktrees.
   Its answer gives the sibling as `project.root`, but `command.cwd` is the
   session's worktree, and batch Agda reads the library file of its working
   directory, so both trees were on the path.  The same command, run from the
   sibling's root, exited 0 in 0.7 s.  Suggested fix: run the batch tools from
   `project.root`.  Until then, in a stack of pull requests with one worktree
   per branch, every worktree but the session's gets its batch verdicts from
   the command line.
+  **Command line comparison**.  Nothing was lost on this work.  The lemmas
   moved with their proofs (one restated more generally), so no goal needed
   exploring, and the three batch errors (a name exported by two imported
   modules, a deprecation warning, a name the project's prelude does not
   re-export) took one edit each.  The refactor touched modules that nearly
   every module imports, so the final gate rechecked 243 modules from source
   in 10 min 7 s, then the test library's 50 in 1 min 40 s, with no warnings.

## Two days later

The session went on to restack the pull request onto a new one that changes a
field of the transaction body from a map to a list, in two eras, and to rebuild
the branch above it: three branches, each in its own worktree, one of them the
session's.

+  **Tools used**.  `check_file` twice, on a properties module in the
   session's worktree; the command line for the two sibling worktrees and for
   every gate.
+  **What worked**.  The first call failed with `UnsolvedMetaVariables` and
   `UnsolvedConstraints` on a `where` helper whose binders had no types.  The
   diagnostic's `involved.metaTypes` named the blocked `IsSet` instances on the
   helper's lines, which pointed straight at the missing annotations.  With
   them added, the second call passed in 24 s, its dependencies cached.
+  **What was awkward or missing**.  The constraint dump ran to some 90 lines,
   nearly all of it unification detail; the first diagnostic's range carried
   the information.  After the change, a trace in the separate test library
   failed with `isValid check failed`.  Finding which step failed, and why,
   took three batch runs of a probe that forces a value into an error message
   (`_ : count ≡ 999`), because agda-mcp cannot load that library's modules:
   its libraries file does not register the main library.  `normalize` on the
   failing expression would have answered in one call.  (The cause was a test
   validator that found a spent input by its output index alone, which the new
   positional indices exposed.)
+  **Command line comparison**.  The batch gates carried the work again: the
   whole closure, then the test library's 50 modules, for each of the three
   branches, two of them in parallel.  The base branch rechecked 164 modules
   from source; the middle one, whose interfaces `check_file` had already
   refreshed, rechecked 95 in 5 min 21 s.  The sibling-worktree limitation
   above kept `check_file` off two of the three branches.
