<!-- File: docs/field-reports/2026-11-29-release-toolchain-follow.md -->

# 2026-11-29, a downstream library follows its upstream to the released Agda 2.9.0

+  **Date**: 2026-11-29.
+  **Harness**: Claude Code 2.1.332.
+  **Model**: Claude Opus 5.5 (Anthropic).
+  **Effort**: medium.
+  **Repository**: a private repository.
+  **Issue or pull request**: not named.
+  **Tools called**: type_of 1.

The session moved a small downstream Agda library (about 20 modules over an
upstream library's flake) from the 2.9.0 nightly and a patched
standard-library 2.3 to the released Agda 2.9.0 and standard-library 2.4.1,
by moving one flake pin.  The only port was three deprecated decision
operators renamed in one module; the library checked with exit 0 and no
warnings afterward.  The make target was the gate throughout; agda-mcp
served one question, to confirm which toolchain it ran.

+  **Tools used**.  One `type_of` with `verbose: true`, on the ported
   module, of the new operator's name, after re-entering the dev shell on
   the new pins: 1.9 s, of which 1.87 s was the lane's first load.
+  **What worked**.  The answer named the wrapper the dev shell writes in the
   checkout, `agdaVersion` 2.9.0, and the registered standard library's name
   and store path, so one call settled the stage: agda-mcp ran the released
   toolchain with no server restart, as the registration's design intends.
   The inferred type was the replacement's, so the rename resolved in the
   file's own scope.
+  **What was awkward or missing**.  Nothing for this work.  agda-mcp was
   not called under the old pins, so this report says nothing about the old
   stage or the switch itself; the lane load was `first`, not `restarted`.
+  **Command line comparison**.  The command line was the right loop here:
   the work was a pin and a textual rename, gated by cold and warm runs of
   the whole library, whose `Checking` and warning counts are read from the
   log.  A per-file tool adds nothing to that; its value was the one
   confirmation of which Agda and standard library a session's server uses.
