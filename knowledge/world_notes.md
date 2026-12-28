# 3D workshop flows: notes for the shell

- `main.start_flow(kind, pc, inst, cat)` calls the static `flow.gd start(...)`. The job is added to
  `main.overlay` (a wrapper with meta "flow", the job is its child), emits `done(ok)` once and frees itself.
  Kinds: install, remove, clean, cables, repaste. "os" returns null unless `minigames/desktop.gd` exists.
- Tests: `var f = load("res://scripts/flow.gd").active(m)`, then `f.test_complete()` and `await m.wait(1.6)`.
  This finishes like a flawless player (all flags set).
- Calling `_finish()` directly (current `shell_test.finish_overlay`) also completes and is enough for
  cleaning, but an install finished that way has screws/cables/panel flags unset. Use `test_complete()`
  when the PC must boot afterwards.
