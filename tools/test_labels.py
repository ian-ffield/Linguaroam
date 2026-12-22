"""Static checks on the name labels above townspeople (QA cycle 2).

The labels are children of the NPC or pedestrian root, while the character is scaled by its height.
The label's bottom must sit just above the crown of the head: the old offsets (2.35 m and 2.5 m) left
the names about half a metre over the head. The crown comes from body_plan.gd (HEAD_Y plus the top
ring of HEAD_RINGS). Run: python3 -I tools/test_labels.py (exit 1 on any failure).
"""
import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
CHECKS, FAILS = [0], []


def check(name, cond, detail=""):
    CHECKS[0] += 1
    if not cond:
        FAILS.append(name)
    print(("PASS " if cond else "FAIL ") + name + ("" if cond else "  " + detail))


def text(rel):
    return (ROOT / rel).read_text(encoding="utf-8")


plan = text("scripts/world/body_plan.gd")
head_y = float(re.search(r"const HEAD_Y: float = ([0-9.]+)", plan).group(1))
rings = re.search(r"const HEAD_RINGS: Array = \[(.*?)\n\]", plan, re.S).group(1)
crown = head_y + max(float(v) for v in re.findall(r"\[\s*([0-9.]+)", rings))
print("crown of the head at height 1.0: %.3f m" % crown)

npc = text("scripts/world/npc.gd")
ped = text("scripts/world/pedestrian.gd")
npc_y = re.search(r"label\.position\.y = ([0-9.]+) \* float\(d\.get\(\"height\", 1\.0\)\) \+ \(([0-9.]+) if",
                  npc)
ped_y = re.search(r"tag\.position\.y = ([0-9.]+) \* float\(look\.get\(\"height\", 1\.0\)\) \+ \(([0-9.]+) if",
                  ped)
check("npc name label offset is found", npc_y is not None)
check("pedestrian name tag offset is found", ped_y is not None)
if npc_y and ped_y:
    for name, m in (("npc", npc_y), ("pedestrian", ped_y)):
        base, bun = float(m.group(1)), float(m.group(2))
        check("%s label starts just above the crown (%.2f m, not under it or far over it)" % (name, base),
              crown + 0.05 <= base <= crown + 0.25, "base=%.2f crown=%.2f" % (base, crown))
        check("%s label bun allowance is small (%.2f m)" % (name, bun), 0.0 <= bun <= 0.2, "bun=%.2f" % bun)
    check("npc and pedestrian labels use the same offset", npc_y.group(1) == ped_y.group(1),
          "%s vs %s" % (npc_y.group(1), ped_y.group(1)))

check("the old 2.35 m name offset is gone", "2.35 * float" not in npc)
check("the old 2.5 m tag offset is gone", "2.5 * float(look.get(\"height\", 1.0)) + (0.3" not in ped)

print("Checks: %d, failed: %d" % (CHECKS[0], len(FAILS)))
sys.exit(1 if FAILS else 0)
