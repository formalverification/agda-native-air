<!-- File: docs/field-reports/2026-12-20-agda-algebras-654.md -->

# 2026-12-20, agda-algebras: the cost of comparing two openings of Group-Op, and sealed views

+  **Date**: 2026-12-20.
+  **Harness**: Claude Code 2.1.353.
+  **Model**: Claude Opus 5.5 (Anthropic).
+  **Effort**: not set.
+  **Repository**: ualib/agda-algebras.
+  **Issue or pull request**: issue 654, pull request 658.
+  **Tools called**: check_file 6.

The session measured why Agda 2.9.0 takes time exponential in the number of
factors to compare two spellings of a product at a concrete group, and found it
in the term that the abstract machine hands back (its decoding copies an
evaluated first factor into the place of the second, and the syntactic-equality
check walks it).  It then added five library modules, a sealed view of an
algebra with the operations behind `opaque` and views for groups and rings,
which bring every probe that cost seconds to under 10 ms.  Almost all of the
Agda in the session was probe modules outside the library's `include` path,
checked with profiling flags, pinned to one core and under a heap cap, so the
command line carried the measurement; agda-mcp carried the five library
modules.

+  **Tools used**.  `check_file` on each of the five new `.lagda.md` modules
   under `src/`, as each was written: 0.46 to 0.63 s each, with the interfaces of
   their imports already built.  Two calls failed usefully: one on a module that
   left the terms of an equation implicit, whose `UnsolvedConstraints`
   diagnostic printed the blocked metas' types, which showed at once that the
   two terms could not be inferred through the term interpretation; the other
   on a probe module outside `src/` (below).
+  **What worked**.  `check_file` as the loop while writing short modules:
   each module checked on the first or second call, and the structured
   diagnostic (code, range, `metaTypes`) was quicker to read than the command
   line's text.  The `project` block made it plain which checkout answered.
+  **What was awkward or missing**.  Two things, as follows.  First, a module
   outside the library's `include` paths cannot be checked: `check_file` on
   a probe module under `probes/` answered `ModuleNameDoesntMatchFileName`, and
   there is no way to pass an extra include directory (the command line's
   `-i probes`).  Probe directories beside `src/`, which this repository now
   keeps under `make probes`, are exactly such modules.  Second, the work was
   profiling: `--profile=definitions`, `--profile=internal` and
   `--profile=conversion` on one module from a removed interface, and a pragma
   flag at a time (`--no-fast-reduce`, `--no-syntactic-equality`) to change
   one thing; none of that is reachable through the server, so about sixty
   probe runs went through the command line (the profile tool asked for in
   agda-native-air issue 134 would have served most of them).
+  **Command line comparison**.  For the measurement, the command line was the
   only loop: it needed include paths, profiles, a heap cap, a timeout, and
   `taskset` pinning, and a cold batch check per run anyway.  For the library
   modules, agda-mcp was as fast as the command line and its diagnostics were
   easier to act on; no hole-driven development was needed, since each module
   was short and its proofs were one or two lines.

## Later in the session: the review's measurements

After the report, the pull request's review asked for the measurements again,
with three more flags (`--call-by-name` above all, the flag of Agda issue 4060).
The session made no agda-mcp call in this part; about a hundred checks ran from
the command line, as follows:

+  **Tools used**.  None.  The work was four new probe modules under `probes/`,
   a script that checks copies of library modules with and without a pragma
   flag, and two sittings of timed runs: `make probes` twice, a copy of every
   probe module with `--call-by-name`, a probe module in a clone of a
   downstream library, reproductions over Agda's builtins alone, and
   `make check` on a copy of `src/` with the flag in every pragma.
+  **Why not agda-mcp**.  The two gaps above, and a third: every run was a
   timing, and the server neither profiles nor checks a module outside the
   library's `include` paths, nor a copy of the library in a temporary tree,
   which is not the checkout the server was started for.
+  **A trap of the command line, worth a guard in a profile tool**.  A scratch
   module outside any library writes its interface beside itself, not under
   `_build`, so deleting `_build` before a timed run forced no recheck, and the
   second run of a pass measured a load (0.04 s).  A profile tool that always
   checks from a removed interface would rule this out.
+  **Command line comparison**.  Unchanged: for timing work the command line
   was the only loop.
