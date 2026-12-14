<!-- File: docs/field-reports/2026-12-04-private-statement-module.md -->

# 2026-12-04, a statement-only module in a private repository

+  **Date**: 2026-12-04.
+  **Harness**: Claude Code 2.1.337.
+  **Model**: Claude Opus 5.5 (Anthropic).
+  **Effort**: xhigh.
+  **Repository**: a private repository.
+  **Issue or pull request**: not named.
+  **Tools called**: `check_file` 5, `type_of` 3.

The session wrote one new literate module of about 450 lines that states a
theorem and proves almost nothing: records of hypotheses, a dozen type
definitions, a data type with three constructors, and one function by
`with`-abstraction over a nested sum.  It also added the module to a barrel
module that re-exports the library.  Every check went through agda-mcp, a
whole-library `make check` was the final gate, and both were green.

+  **Tools used**.  `check_file` on the new module: the first call (28.4 s,
   cold) reported one `UnequalTypes` at a statement's declared universe,
   with `expected` and `actual` filled in (`Type₂` against `Type₁`), which
   named the fix; after it, each recheck took 2.9 to 3.0 s.  `check_file` on
   the barrel module took 11.1 s and was green.  `type_of` from the
   module's top-level scope, as a consumer would write against it: a first
   load of 2.7 s, then answers in 11 to 217 ms.
+  **What worked**.  The consumer-side `type_of` calls found two usability
   defects that `check_file` cannot see, because the module itself was
   well-typed: a record opened without `public` was not in scope from the
   lane's top level (`NotInScope`, with Agda's own "did you mean" naming
   the qualified spelling), and a private abbreviation used in the
   signatures leaked into displayed types as an unwritable qualified name.
   Both were fixed (a public open; a public name for the abbreviation)
   before the module was committed.  The `expected` and `actual` fields of
   the `UnequalTypes` diagnostic made the universe repair a one-line edit.
+  **What was awkward or missing**.  Nothing blocked.  One small thing: a
   `type_of` answer on an unapplied projection with implicit arguments
   prints the implicit metas with their context, which reads as an error
   at first glance but is not one.  The module had no holes, so
   `get_goal` and `fill_hole` were not used.
+  **Command line comparison**.  For a statement-only module the agda-mcp
   loop was as fast as the command line and gave more: the warm rechecks
   took 3 s, and the `type_of` consumer check has no command-line
   equivalent short of writing a scratch module.  The command line remained
   the final gate: the project's `make check` (9 min 9 s for the whole
   library, with the new module's interface deleted first, under the
   Makefile's heap cap) was green.
