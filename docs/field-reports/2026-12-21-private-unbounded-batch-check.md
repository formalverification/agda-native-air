<!-- File: docs/field-reports/2026-12-21-private-unbounded-batch-check.md -->

# 2026-12-21, a private repository: fourteen new literate modules over two libraries

+  **Date**: 2026-12-21.
+  **Harness**: Claude Code 2.1.353.
+  **Model**: Claude Fable 5.2 (Anthropic).
+  **Effort**: max.
+  **Repository**: a private repository.
+  **Issue or pull request**: not named.
+  **Tools called**: check_file 21.

The session wrote fourteen literate Agda modules in a git worktree of a
private library that builds on two public ones, had them read by fresh
sessions in two rounds, and repaired what the readers found.  It called one
agda-mcp tool, `check_file`, 21 times, for single-module verdicts while
writing and repairing.  Every check that needed a time limit, a heap cap, a
profile or the whole project went through the command line: about thirty
calls on single modules and thirty of the project's own gate, some of them
six runs each.  One `check_file` call did not come back, and stopping it and
finding its cause took about ten minutes of the kind of work the server
exists to remove.

+  **Tools used**.  `check_file` only.  Sixteen calls answered `exitCode` 0
   and four answered 42, three of those with one diagnostic that named its
   code (`ClashingDefinition`, `NotInScope`, `MetaCannotDependOn`) and its
   range.  The times were 1.4 s to 8.4 s, the median 2.8 s, on modules of a
   few hundred lines whose dependencies had interface files; the longest
   was a module that rechecked several edited dependencies on the way.  One
   call ran past 120 s, the harness moved it to the background, and it was
   cancelled (below).
+  **What worked**.  In a new git worktree the server used the worktree's
   own registry and wrapper once the project's shell had been entered
   there: every answer named the worktree as `project.root`, with
   `rootSource` `nearest-agda-lib`.  A file outside every library, in a
   scratch directory, was checked too, with that directory added as an
   include path and the same registry (`rootSource` `server-config`), so a
   throwaway probe that imports the project's modules needs no command
   line.  The verdict by exit code was right every time, including on a
   file whose only diagnostic was a warning: an import list that named an
   identifier renamed an hour before came back `success: true` with a
   `ModuleDoesntExport` diagnostic of severity `warning`, which is Agda's
   own answer and worth knowing after a rename.
+  **What was awkward or missing**.
   +  **A check that does not end cannot be bounded or stopped from the
      client**.  One definition made the type checker unfold a decision
      procedure of a dependency while comparing two types, and the check
      never finished.  `check_file` takes no time limit, so the call ran
      until the harness moved it to the background at 120 s.  Cancelling
      that background task answered that cancellations are "fire and
      forget", with no confirmation from the server, and the `agda` process
      it had started went on at one full core and 2 GB resident.  Other
      sessions on the machine were running `agda` as well, so finding the
      process to kill meant reading the working directory and command line
      of each one under `/proc`; it was killed by its process id 4 minutes
      20 seconds after it started.  Any one of the following would have
      removed that: a time limit argument on the batch tools; the child's
      process id in the answer, or in the text the harness shows when it
      moves the call to the background; killing the child when the request
      is cancelled; a default heap cap taken from the project's own gate,
      which runs under `+RTS -M6G`.
   +  **The bisection that followed was a command-line job**: a truncated
      copy of the module under `timeout 120`, then `timeout 60`, several
      times, because a second unbounded call was not worth the risk.  A
      bounded `check_file` would have served, and its hole list would have
      shown which truncation points were holes.
   +  **Costs cannot be measured through the server**.  The project asks
      for each new module's own check time under the gate's heap cap, from
      `--profile=modules`.  `check_file` passes no flags, and its
      `elapsedMs` includes the start of the process and the loading of
      every dependency, so all thirteen figures, and the before-and-after
      runs of the gate, came from the command line.
   +  **Sub-sessions did not use the server**.  Four reading sessions
      type-checked dozens of probe files of their own, all by the command
      line their brief gave them.  Three of them said why: they took a file
      outside the registered root to be out of the server's reach.  It is
      not (above), but nothing in the tool's description says that a file
      outside every library is checked against the session's registry.
+  **Command line comparison**.  For a verdict on one module the two were
   equally fast, and the structured answer (a code to branch on, a range,
   `success` from the exit code alone) was the better one to act on.  The
   command line was the more efficient loop for everything else this work
   needed: a bound on a check that might not end, the gate's heap cap, the
   profile, and the whole project in one run.  By count that was about
   three calls in four.  The knowledge lane (`type_of`, `get_goal`,
   `normalize`) was not used at all: the modules were written a definition
   at a time from proofs worked out on paper, and each failed check was
   repaired from its one diagnostic.
