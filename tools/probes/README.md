# Conversation probes

Nine scripted multi-turn talks (`probe_wide.py` … `probe_wide9.py`) that play realistic learner conversations through the talk engine in `scripts/core/dialogue.gd` and print each NPC reply.

Run from the repository root, one at a time:

    python3 -B -I tools/probes/probe_wide.py > /tmp/probe_wide_out.txt 2>&1

Compare with the accepted output in `tools/probes/baselines/probe_wide_A2.txt` (the same name pattern for every probe):

    diff tools/probes/baselines/probe_wide_A2.txt /tmp/probe_wide_out.txt

A diff means an NPC reply changed. Read the changed lines and judge them; do not accept or overwrite a baseline automatically. The probes write nothing to the project.
