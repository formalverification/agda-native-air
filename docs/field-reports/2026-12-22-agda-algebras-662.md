<!-- File: docs/field-reports/2026-12-22-agda-algebras-662.md -->

# 2026-12-22, agda-algebras: deprecation notices reworded before a release

+  **Date**: 2026-12-22.
+  **Harness**: Claude Code 2.1.357.
+  **Model**: Claude Opus 5.5 (Anthropic).
+  **Effort**: not recorded (the session's brief asked for high).
+  **Repository**: ualib/agda-algebras.
+  **Issue or pull request**: issue 662, pull request 663, issue 660.
+  **Tools called**: resolve_name 1.

The session prepared the release v3.1.0 of agda-algebras (issue 660), which
writes no Agda, and before it reworded eight texts under `src/` that named
v3.1 as the version of a removal (pull request 663).  One of them is the
message of the `WARNING_ON_USAGE` pragma on the deprecated caret `_̂_` in
`Setoid.Algebras.Basic`; the other seven are prose.  So the only change inside
an Agda block was a string literal.  `make check` passed (exit 0, 69 s, nearly
every module checked again since `Setoid.Algebras.Basic` changed), and a
scratch module outside the tree that used `_̂_` printed the new message as its
warning.

+  **Tools used**.  One `resolve_name` call, 477 ms, of which 440 ms was the
   lane's first load of the file: what `_̂_` names in
   `Classical.Structures.Group.Conjugation`, which holds 6 of the 19 lines
   outside `Legacy/` where a grep finds the caret.  The answer was
   `Setoid.Algebras.Basic._^_`, with the provenance chain naming the opening of
   `Setoid.Algebras.Basic` at line 63 and the definition: the module imports
   `_^_` renamed to `_̂_`.  Of the other 13 lines, 12 are in a demonstration
   module that defines a caret of its own, and one is the deprecated
   definition.  So no module uses the deprecated name, which is why `make
   check` printed none of its warnings.
+  **What worked**.  The provenance chain answered in one call a question about
   scope that grep answers wrongly: a grep finds the deprecated name's spelling
   in 19 lines, and none of them is a use of it.  The question mattered here,
   because the reworded message is shown only where the name is used.
+  **What was awkward or missing**.  The session ran `make check`, the site
   build and the other gates in the background in the same checkout, and asked
   the lane nothing while they ran, for fear that a lane load would write
   interface files under `_build` while `make check` wrote them.  The server's
   instructions do not say whether a lane and a batch check of one checkout may
   run at once.  To see the new warning, the session wrote a scratch module in
   a directory of its own with an `.agda-lib` file and checked it with the
   checkout's Agda wrapper, which needed `-i .`, since the wrapper fixes the
   include path; `check_file` on a file outside the project root was not
   tried.
+  **Command line comparison**.  For a change to one string, the command line
   was the right loop: `make check` is the gate, and nothing needed a goal or a
   hole.  agda-mcp's value was the single question about what a name resolves
   to, which the command line answers only by reading import blocks by hand.
