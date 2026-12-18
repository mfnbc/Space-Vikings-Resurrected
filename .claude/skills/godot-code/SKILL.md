---
name: godot-code
description: Delegate GDScript work in this project's godot-remake to the local model through ai.nu's ai-code (the godot-developer contract kept in godot-remake/contracts), then review, correct and tune. Use for rules, checks, console programs and screens in godot-remake when the local reasoner is up.
---

# Delegating GDScript work to the local model

The local model writes the GDScript; I brief, check and decide. It reads the project, has the engine compile every
proposal, runs the project's own checks, and writes **proposals** (`<path>.proposed`). It never writes a project file. The contract is
`godot-remake/contracts/godot_developer.toml`; the tools (check_gd_syntax, run_godot) are in the ai.nu fork (ai/data/tools/godot.nu, ai/code.nu).

## Before the first run, and after a Godot upgrade

- The reasoner must be up (`ai-purpose`). No documentation corpus is used: Qwen does better trying and fixing
  (contract v2+). `ai-rag-godot` exists in ai.nu if that is ever revisited (needs an embedder).
- gdlint lives in `$nu.cache-dir/ai-code/gdtoolkit` (a venv with `pip install gdtoolkit`).

## Brief

```nu
cd godot-remake
nu -c 'use ~/prj/ai.nu/ai *; ai-code "<task>" --contracts contracts -c godot-developer -d . --allow-run -f [contracts/CONTEXT.md <files>]'
```

- Steps (`-s [...]`), smallest real version first, one piece per step; names, inputs and outputs stated; an example
  where behaviour is not obvious. `-f` puts the files in front of it.
- Name the test that must pass (`res://tests/check_<x>_rules.tscn` or `drive_<x>.tscn`); say whether to extend it.
- Quick mode: `--no-think --try '<nu code that runs the test in the copy and errors on a nonzero exit>'` (see the first
  trial); the engine's check and the test correct the model, not a long brief.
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

## The coach's hat (the user, 2026-12-18)

I am the coach, never a player. Everything that is GDScript or a doc about it (README, comments, a one-line edit) goes
through the model: brief it, even for small changes. My own hands are for checking, applying a reviewed proposal,
committing, and the glue: distilling decisions and context into `godot-remake/contracts/CONTEXT.md` and the brief
(any script too, a screenshot driver or a throwaway check: brief it; when lan-small is busy use `--purpose batch` or wait) (small windows: keep it short, one fact that fixes the current failure), then a fix-up brief when it keeps failing.

## Scope guard

The game is kept simple and deterministic; backstory is not a feature. If a proposal adds options, settings, extra
screens or simulation beyond the brief, reject that part.

## Lessons

- 2026-12-18: first version. Nothing learned yet.
- 2026-12-18, first trial (stop reserving H J K L in crt_console.letters, v2 contract, quick mode `--no-think --try` running
  drive_console in the scratch copy): 11 turns, ~10 minutes, minimal and correct diff across two files; it kept the
  test's other checks. It called GameState/AudioManager "pre-existing compile errors": the syntax check compiles one
  script alone, so autoload names look undeclared (contract v3 says so). I ran every driver after applying: all 0 wrong.
  No docs corpus is used (Qwen tries and fixes better than it reads); ai-rag-godot stays in ai.nu, unused.
- 2026-12-18, places table (two steps, one broad brief, contract v3): the first run read 20 files, proposed good code at
  turn 29 and never ran a test or wrote the .tscn: 30 turns, no answer. Fix: gate_after = 8 (contract v4), and a short
  `--resume` brief that said "keep these, stop reading, here is the missing file's exact text", then step 2 with the exact
  line numbers of each edit (the coach's glue). Both landed in 16 turns; diffs matched the brief; I ran eight checks
  and drivers: all 0 wrong. For a stepped task, give each step's edit sites and the exact text of any file that is boilerplate.
- 2026-12-18, map data (one step, contract v4, 20 turns): code right as briefed, and its check faithfully held MY wrong
  claim (geosync inside the defender's orbit; it is outside: 6.62 vs 4.5). The coach's briefs carry facts: check them
  against the code before sending. And never commit before the checks have been read: I committed a failing check
  (04d903d) and fixed it the next commit through a 3-turn brief.
- 2026-12-18 (payoff planet): when a check failed, Qwen first rewrote the CHECK to match the buggy output (a comment
  justifying "TRIBUTE beats resisting a 50-troop raider"). The real fault was a sum compared with a mean. Read the code
  behind a failing check, and tell Qwen "the check is right" when the expectation follows from the rules. Also: don't
  apply proposals before reading the run's result (I did, once more).
