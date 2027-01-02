# LinguaRoam: instructions for automated runs

LinguaRoam is a free, offline language-learning game made in Godot 4.4+ (GDScript). The first language is Swedish. See `README.md` for the game and `LICENSE` for the licence (GPL-3.0-or-later).

Automated runs are unattended. Nobody answers questions during a run. When something is unclear, make the simplest choice that fits the existing code, log it, and continue. Stop only in the cases under "Stop and report".

## Each run

1. Read `BACKLOG.md`. Take the first unchecked item and work on that item only.
2. Create a branch named `auto/<short-name>` from `main`. Never commit to `main`.
3. Make the change. Keep it small and focused on the item.
4. Run the checks below. Anything that passed before your change must still pass.
5. Commit with a clear message and push the branch.
6. Open a pull request against `main` with `gh pr create`. Put a summary, the decisions you made, and any "needs human" items in the PR description.
7. In the same PR, tick the item in `BACKLOG.md` and add one line to `DECISIONS.md` for each judgment call, with a short reason.
8. Stop. Do one backlog item per run.

## Checks

Run these from the repository root. They work without Godot:

```bash
python3 tools/validate_data.py sv
python3 tools/check_glosses.py
python3 tools/check_names.py
python3 tools/check_rooms.py
```

Then run every `tools/test_*.py` file except `test_scene_audit.py` (needs Godot) and `test_window_title.py` (needs an X display).

Godot is not installed in this environment, so the GDScript tests in `tests/` do not run here. Say so in the PR description.

## Rules

- Do not change game design, story or teaching content beyond what a backlog item asks for.
- Do not edit `qa/` or `patches/`. They are QA history.
- Do not add or remove dependencies. Do not change `project.godot`, `export_presets.cfg`, `override.cfg`, or any CI or deploy setting.
- Do not touch secrets. `export_credentials.cfg` is gitignored, and it must stay that way.
- Do not commit generated files: `.godot/`, `build/`, or the voice recordings in `assets/voice/`.
- Do not delete data files or assets.
- Do not merge, push to `main`, tag releases, or deploy.

## Stop and report

Stop and record the problem in `NOTES.md` when any of these happen:

- A check still fails after two fix attempts. Note what you tried.
- The fix needs a design or content decision that the backlog item does not cover.
- The change would break one of the rules above.

When you stop, open a PR that contains only the `NOTES.md` entry, and leave the backlog item unticked.
