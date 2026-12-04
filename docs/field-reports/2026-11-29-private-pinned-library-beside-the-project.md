<!-- File: docs/field-reports/2026-11-29-private-pinned-library-beside-the-project.md -->

# 2026-11-29, a private repository: a second library registered beside the project's own, with the two depending on each other

+  **Date**: 2026-11-29.
+  **Harness**: Claude Code 2.1.332.
+  **Model**: Claude Fable 5.2 (Anthropic).
+  **Effort**: not recorded.
+  **Repository**: a private repository.
+  **Issue or pull request**: not named.
+  **Tools called**: check_file 2, definition_of 2, type_of 1.

The session wrote no Agda.  It changed how a project gets some of its
modules: a few dozen that had been a committed copy of another repository's
sources became a pinned flake input, which the dev shell copies into a
gitignored directory of the checkout and registers as a second Agda library.
That library depends on the project's own library, and the project's library
depends on it in turn, which Agda 2.9.0 accepts.  The question for agda-mcp
was whether a server started for the checkout, whose registry now holds four
libraries, still checks a project module that imports the second library,
finds definitions there, and checks a file of the copy itself.  It does, with
no change to the server's registration.  The gate was the project's own
`make check`, run from the shell, and the tools were called five times, as an
acceptance test of the new layout and not as the working loop.

+  **Tools used**.  `check_file` on a project module that imports the second
   library: `success: true`, exit 0, 2.9 s with every interface present.
   Its verbose echo listed the four registered libraries, the new one among
   them, with `selectedLibraries` holding the project's library alone: the
   second library was reached through the project library's `depend:` line,
   and nothing had to be added to the server's flags.  `definition_of` on a
   name the module imports from the second library returned the file and
   line in the copy, with the declaration's source, in 1 ms: an earlier
   call had loaded the file into the live lane, which took 2.7 s.  `type_of`
   on the same name: 12 ms.  `check_file` on a file of the copy: `success:
   true`, 2.4 s, and its `project.root` was the copy's directory
   (`rootSource: nearest-agda-lib`), with no `rootMismatch`.
+  **What worked**.  The verbose echo of `check_file` is the right evidence
   for a registry change: it shows the libraries file the call used and every
   library it registers, so "the server sees the new library" is read from
   the answer and not inferred from a green check.  A file in a library
   registered by the same checkout, though it sits in a dependency directory
   with a library file of its own, was accepted as that library's and
   checked against the checkout's registry.  `definition_of` crossed the
   library boundary without being told about it.
+  **What was awkward or missing**.  Two small things.  First, deprecation
   warnings raised in the second library's modules came back as the
   diagnostics of the project module that imports them: ten `UserWarning`
   entries, each with its own `file` in the copy, on a call whose file had no
   warning of its own.  The `file` field makes this readable, but a caller
   that counts diagnostics to judge a module would count another library's.
   A field that says how many diagnostics are in the file asked about would
   help.  Second, the first `definition_of` used a name that was not in
   scope (the caller's mistake); the answer was a clear in-band error with
   `stage: name`, which is right, but it offered no near names, where Agda's
   own `NotInScope` message suggests some.
+  **Command line comparison**.  For this work the command line was the
   more efficient loop, and the tools could not have replaced it: the work
   was a flake, a shell hook, a Makefile and CI workflows, checked by a full
   `make check` (about three minutes cold) and by a mutation run from a
   script.  The tools were the efficient way to answer the one question they
   were asked, whether the editor-side lane works under the new registry:
   five calls and under ten seconds, where the same proof from a shell would
   have been an `--interaction-json` script.  `check_project` was not called;
   the gate ran from the shell so that its log could be kept and counted.
