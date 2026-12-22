# Backlog

Work from the top. One item per run. Tick an item in the same PR that does the work.

- [ ] **Add the missing glosses.** `tools/check_glosses.py` reports three words with no English meaning: "hmm", "hänger" and "säkert". Add an English meaning for each one to `data/sv/glosses.json`, using the existing format. Verify with `python3 tools/check_glosses.py` and `python3 tools/validate_data.py sv`.
- [ ] **Skip the Godot test cleanly when Godot is missing.** `tools/test_scene_audit.py` falls back to a hardcoded path under `/home/user/Downloads` when the `GODOT` variable is not set. If the default path does not exist, print a clear message and skip, the way `tools/test_window_title.py` skips without an X display. Keep using `GODOT` when it is set.
