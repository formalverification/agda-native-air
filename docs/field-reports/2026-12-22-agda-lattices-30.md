<!-- File: docs/field-reports/2026-12-22-agda-lattices-30.md -->

# 2026-12-22, agda-lattices: timing probe modules that live outside the library's include path

+  **Date**: 2026-12-22.
+  **Harness**: Claude Code 2.1.357.
+  **Model**: Claude Opus 5.5 (Anthropic).
+  **Effort**: high, as the session's brief asked; the setting itself was
   not read.
+  **Repository**: ualib/agda-lattices.
+  **Issue or pull request**: issue 30, pull request 31.
+  **Tools called**: check_file 1.

The session added three probe modules under `probes/`, outside the
library's `src/`, which time what it costs Agda to compare two spellings of
one meet or join at the library's concrete lattices, and a `make probes`
target that checks each of them with `-i probes`, from a removed interface,
under a 4 GB heap and a timeout, with `--profile=definitions`.  It measured
them in one sitting pinned to one core (two runs of the target, then ten
copies, five of which exhausted the heap), and recorded a decision from the
figures.  All of that ran on the command line: the session's brief kept
every module with a probe of unknown cost off the server, which runs Agda
with no heap cap, and asked for every timing from the command line.

+  **Tools used**.  One call: check_file on `probes/Probes/Control.agda`, the
   control module, whose probes were known to cost nothing.  It answered in
   41 ms with `success: false`, exit 42, and one diagnostic,
   `ModuleNameDoesntMatchFileName`: the module `Probes.Control` was looked
   for under each include path the server passes, and the list shows that
   the server adds the file's own directory (`probes/Probes/`), not its
   module root (`probes/`).  The batch command that the target runs,
   `agda -i probes probes/Probes/Control.agda`, checked the same file.
+  **What worked**.  The diagnostic was exact: its message lists every path
   searched, which made the cause plain at once, and the verdict came back
   in well under a second, before any import was loaded.
+  **What was awkward or missing**.  A file outside the library's include
   paths can be checked only if the server is told its module root.  A
   per-call include path (or one inferred from the module's name, as Agda's
   message itself infers the paths it tried) would let a session check
   probe or scratch modules that sit beside a library, which is the usual
   place for them.  For timings the server is not the tool in any case,
   since a timing wants a cold process pinned to one core under a heap cap,
   but checking a cheap probe module after an edit is a fair use, and here
   it was refused.
+  **Command line comparison**.  The command line was the more efficient
   loop for this work: every check was a timing or a heap probe, read from
   `--profile=definitions` and `/usr/bin/time`, and the server's single call
   could not have replaced any of them even had it succeeded.
