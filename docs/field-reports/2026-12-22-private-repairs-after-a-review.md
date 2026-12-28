<!-- File: docs/field-reports/2026-12-22-private-repairs-after-a-review.md -->

# 2026-12-22, a private repository: repairs after a review, one module at a time

+  **Date**: 2026-12-22.
+  **Harness**: Claude Code 2.1.357.
+  **Model**: Claude Fable 5.2 (Anthropic).
+  **Effort**: max.
+  **Repository**: a private repository.
+  **Issue or pull request**: not named.
+  **Tools called**: check_file 11.

The session that wrote an earlier report on this work came back to it after a
review of its pull request: about twenty findings, most of them on prose,
some asking for new statements, a new module, and library lemmas in place of
local copies.  The repairs touched twenty literate modules, one of them new.
The server was used for six of them, the ones whose code changed in more than
a name: one `check_file` per module as soon as its edit was written, with the
project's gate run from the shell after each batch.  The ten calls fell
within a hundred minutes; nine ended with exit code 0 and one with 42.

+  **Tools used**.  `check_file` only, ten times: nine answers with exit code
   0, in 1.4 s to 7.6 s (median 2.9 s), and one with exit code 42 in 4.9 s.
   An answer with exit code 0 is 350 bytes, so a call costs almost nothing to
   read.  The later calls passed `maxDiagnostics` 4 or 5.
+  **What worked**.  The verdict per module, seconds after the edit, with the
   dependencies' interfaces already built: a new module of four hundred lines
   checked in 2.9 s on its first call, and in 2.3 s after its definitions
   were moved between its inner modules and made private.  Each answer names
   the tree it checked; with two detached worktrees of the same repository
   open for readers, that was worth having.
+  **What was awkward or missing**.  Three things, as follows:
   +  The one failure was hard to read.  A local lemma had been replaced by
      a library lemma with the same name and conclusion that takes its
      arguments in another order: the equivalence first and the two decision
      procedures after it, where the local one took the procedures first.
      At two call sites whose procedures were written with underscores in
      them, the answer was four diagnostics, 9.5 kB together:
      `UnsolvedConstraints` and `UnsolvedMetaVariables` of about 4 kB each,
      and two `InversionDepthReached` warnings.  None named the lemma whose
      arguments were unsolved, or its declared type; the fix came from
      reading that type in the library's source and writing the arguments
      out, and the next call ended with exit code 0.  A diagnostic for an
      unsolved argument that printed the head symbol's declared telescope
      would have saved the detour.
   +  `check_file` takes no heap cap and no time limit of its own.  The
      review had found a restatement that exhausts 4 GB at a concrete
      instance, and reproducing it, with its control, needed `+RTS -M4G`
      under `timeout` from the shell (heap exhausted after 24 s; the control
      ends with exit code 0 in 2.4 s).  A call that is expected to fail by
      exhaustion cannot be made through the server safely.
   +  Three reader subagents type-checked twenty probe files of their own.
      They were given batch Agda in a detached worktree, not the server:
      each needed a frozen tree that the main checkout's edits could not
      reach, and a heap cap on every run.
+  **Command line comparison**.  For a module-sized edit the server was the
   faster loop, since one call replaces entering the shell and reading a log.
   The command line stayed necessary for three things: the gate over all
   forty-four modules, which is what the pull request's checks run; the
   per-module times, taken with `--profile=modules` under the project's heap
   cap (I did not look for a way to get them from the server); and every run
   that needed a cap or a timeout.  Prose-only edits to a literate module
   were not sent to the server; the gate covered them.

## Later, 2026-12-27: a person's edits checked before a push

The author of the pull request edited one literate module by hand, in an
editor with its own Agda session, and asked the session to check the result
and push it.  One more `check_file`, at effort high.

+  **Tools used**.  `check_file` once: exit code 0 in 2.4 s, no diagnostic.
+  **What worked**.  The answer said how it was reached:
   `checkedFromSource: false`.  The editor's Agda had already written the
   module's interface, so the call confirmed that the interface was current
   and type-checked nothing.  Without that field the green verdict would
   have read as a check of the person's edits.
+  **What was awkward or missing**.  A verdict from source then needed the
   shell: find the module's interface under the build directory, remove it,
   and run batch Agda on the file.  A `fromSource: true` argument to
   `check_file`, which rechecked the one file whatever its interface says,
   would have kept that inside the server.  This is the case the argument is
   for: someone else's edits, about to be pushed under a statement that they
   were checked.
+  **Command line comparison**.  The same three things as before stayed in
   the shell: the gate over all modules, the module's time under the heap
   cap (three runs, to confirm a cost stated in its prose), and the forced
   recheck above.
