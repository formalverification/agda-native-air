<!-- File: docs/field-reports/2026-12-09-fls-dijkstra-collateral-return.md -->

# 2026-12-09, formal-ledger-specifications: a collateral rule ported to a second era

+  **Date**: 2026-12-09.
+  **Harness**: Claude Code 2.1.341.
+  **Model**: Claude Opus 5.5 (Anthropic).
+  **Effort**: max.
+  **Repository**: IntersectMBO/formal-ledger-specifications.
+  **Issue or pull request**: not named.
+  **Tools called**: check_file 5, fill_hole 2, type_of 1, get_diagnostics 1.

The session ported a transaction-body field pair and the accounting and rule
changes that use them from one era of the specification to the next: two new
record fields with accessor classes and a foreign mirror, three definitions,
and edits to two transition rules and a witnessing rule, in four commits.  The
verdicts came from batch runs: the edited modules one at a time, then the
era's umbrella (69 modules from source, 4 min 46 s), then the whole closure (70
modules, about 5 min) and the test library against the working copy (42
modules, 1 min 44 s), all with no warnings.  A scratch probe module, in a copy
of the tree with its own `_build/`, ran the changed rule end to end on fourteen
cases (16 s warm), and a battery of four one-line reverts of the change showed
that each is caught by a specific case.

+  **Tools used**.  `check_file` on each edited module after each edit (17 to
   27 s for a module, 109 s for one that imports most of the era); two
   `fill_hole` calls on a temporary hole to settle an instance-search question
   (about 21 s each); one `type_of` that could not answer (below); one
   `get_diagnostics` run by mistake while the batch gate held the same
   `_build/` (it only read interfaces, `checkedFromSource: false`, 15 s).
+  **What worked**.  `fill_hole` on a temporary hole was the right instrument
   for "does instance search decide this new relation, and does a hand-written
   instance help or hurt?".  The first candidate (with no instance of its own)
   came back `ok`; the second, after adding the instance an analogous opaque
   definition needs, came back `type_error` with the stuck constraint naming
   both candidates.  Two calls answered a design question, each with Agda's own
   evidence, and the file was restored byte for byte both times.
+  **What was awkward or missing**.  `type_of` at the top level of a
   parameterized module cannot see the module's parameters, so an expression
   over the module's types failed with `UnequalTerms` (a type "should be a
   sort, but it isn't": at the top level it is a function of the parameters).
   The workaround was the temporary hole above, which costs an edit and a
   batch check.  An option to elaborate an expression in the scope of the
   module's parameters, as a hole after the header would, would have made the
   first query answer in a second.  The scratch probe tree, outside every
   registered root, was out of the server's reach, so it ran on the command
   line.
+  **Command line comparison**.  For the verdicts the command line was the
   right loop: the change touched a record that nearly every module of the era
   imports, so the useful checks were the era's umbrella and the whole closure,
   run detached from one script with the test library and code generation
   after them, and the probe lived in a copy of the tree.  The server was the
   better tool for the one design question, where an exact candidate list beat
   reading a failed batch log.
