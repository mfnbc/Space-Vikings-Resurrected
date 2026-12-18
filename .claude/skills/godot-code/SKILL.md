---
name: godot-code
description: Delegate GDScript work in this project's godot-remake to the local model through ai.nu's ai-code (the godot-developer contract kept in godot-remake/contracts), then review, correct and tune. Use for rules, checks, console programs and screens in godot-remake when the local reasoner is up.
---

# Delegating GDScript work to the local model

The local model writes the GDScript; I brief, check and decide. It reads the project, searches the engine's class
reference and the GDScript guides (the `godot` corpus), has the engine compile every proposal, runs the project's own
checks, and writes **proposals** (`<path>.proposed`). It never writes a project file. The contract is
`godot-remake/contracts/godot_developer.toml`; the tools (check_gd_syntax, run_godot, search_godot_docs) and
`ai-rag-godot` are in the ai.nu fork (ai/data/tools/godot.nu, ai/code.nu).

## Before the first run, and after a Godot upgrade

- The reasoner must be up (`ai-purpose`). Build or refresh the corpus: `nu -c 'use ai *; ai-rag-godot'`
  (signatures from `godot --doctool` for the installed engine, plus the GDScript guides).
- gdlint lives in `$nu.cache-dir/ai-code/gdtoolkit` (a venv with `pip install gdtoolkit`).

## Brief

```nu
cd godot-remake
nu -c 'use ~/prj/ai.nu/ai *; ai-code "<task>" --contracts contracts -c godot-developer -d . --allow-run -f [<files>]'
```

- Steps (`-s [...]`), smallest real version first, one piece per step; names, inputs and outputs stated; an example
  where behaviour is not obvious. `-f` puts the files in front of it.
- Name the test that must pass (`res://tests/check_<x>_rules.tscn` or `drive_<x>.tscn`); say whether to extend it.
- A long task goes in a background Bash call; its log is in `$nu.data-dir/ai-code/`.
- Write long briefs with the Write tool into a file; do not compose them through the shell.

## Review (the model is not the last gate)

1. A clean git tree first (checkpoint), so a bad proposal is one `git checkout` away.
2. `ai-code-proposals -d .` for the diffs. Read every one against the brief: did it do every item, and nothing else?
3. Apply into a working tree (`mv f.proposed f`), then run what the model ran, myself: the check or driver
   (`godot --headless --fixed-fps 60 --path . res://tests/<x>.tscn`) and gdlint (`$nu.cache-dir/ai-code/gdtoolkit/bin/gdlint`).
   A proposal that compiles can still be wrong; read the numbers in rules changes.
4. Commit under the repo's rules, saying the code was proposed by the local model and reviewed.
5. A mistake it makes twice becomes a rule in the contract's Lessons (raise `version`).

## Scope guard

The game is kept simple and deterministic; backstory is not a feature. If a proposal adds options, settings, extra
screens or simulation beyond the brief, reject that part.

## Lessons

- 2026-12-18: first version. Nothing learned yet.
