# Paused by the user on 2026-12-27
Unmerged working copies of the agents (only files that differ from `game/`), unreviewed.
- core: rules/data are in `game/`; texts in progress
- world: 3D bench, flow.gd, clean3d.gd; was matching GPU power socket and PSU orientation, then dark room (see design_shots/stil_1_temnyi.png)
- shell: main, panels, phone, tutorial; was re-laying out the bench for the dark theme; full loop passed tests before clean3d was wired in
- parts: 80+ models are in `game/`
Known: light-theme colours left in panels (disabled cards, hint row, coloured headers), toasts stack, cleaning order fails in shell_test.
Next: finish world -> shell -> integrate -> QA -> APK. Then stage 2 (city, soldering, microscope services, OS, quests, lab novelties).
