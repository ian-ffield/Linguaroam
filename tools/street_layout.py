#!/usr/bin/env python3
# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
"""Makes the table of street offsets for the city grid (0.9.31), printed as GDScript.

The city grid has a street every PITCH (50 m). Each street may be moved by a small offset, so the
blocks differ in size (26 to 42 m instead of 34 m). The rules:
  * streets that the bus route, the tram avenue, the old town, the river or the centre rely on stay
    exactly on the grid (FIXED_X, FIXED_Z);
  * a street that bounds a special block (university, mall, metro, petrol, hospital...) is tied to
    the street on its other side, so each such block stays exactly 34 m square (union of streets);
  * every other street gets a random whole-metre offset from -4 to 4.
Run:  python3 tools/street_layout.py          (prints the two dictionaries for city.gd)
"""
import random

LIMIT = 8                                    # the grid runs over streets -8 to +8
FIXED_X = {-1, 0, 1, 6, -6}                  # x streets the old town, the blue bus (x = 0) and the bus turns (x = ±300) rely on
FIXED_Z = {-3, -2, -1, 0, 1, 2}              # z streets: the tram avenue (z = -150), the river's cross streets (z = -100, -50), the bus route (z = 100), the old town
SPECIAL = [  # the 12 special blocks (SPECIAL_BLOCKS in city.gd), the petrol, charging and hospital blocks, and the 7 metro entrances
    (-6, -4), (-5, -4), (-5, -5), (-6, -5), (4, 3), (-5, 2), (5, -4), (-7, -3), (6, 5), (3, -3), (-5, -1), (1, -6),
    (1, 1), (-2, 1), (0, 1),
    (0, 2), (3, 2), (-3, 2), (0, -3), (0, 5), (-3, -3), (-3, 0),
    (-6, -3), (4, -5), (6, 3), (-2, 7),  # the four mini centrums (0.9.39), each 34 to 36 m square
    (5, -1), (3, 1), (-3, 1)]            # the three skyscrapers (0.9.39)


SPECIAL_TOLERANCE = 2   # a special block may be up to this many metres wider than 34, never narrower
MAX_SHIFT = 4                                # every other street moves at most this far from the grid
NORMAL_STEP = 4                              # neighbouring streets of an ordinary block differ by at most this: blocks stay 30 to 38 m


def _chain(axis):
    """The special blocks' columns (for x: the column i, for z: the row j) and their closeness rule."""
    return {i if axis == "x" else j for (i, j) in SPECIAL}


def _solve_axis(axis, fixed, seed):
    """One axis: a random offset for each street, by backtracking along the line of streets. Returns
    {street index: offset} for the streets that move, or None when no layout is found from this seed."""
    rng = random.Random(seed)
    special = _chain(axis)
    lines = list(range(-LIMIT, LIMIT + 1))
    values = {}

    def allowed(k, v):
        # The pair of streets on either side of block k-1 is checked first, even when k is pinned
        prev = values.get(k - 1)
        if prev is not None:
            if (k - 1) in special:
                # width = 34 + (v - prev): a special block may only widen, by up to SPECIAL_TOLERANCE
                if not (0 <= v - prev <= SPECIAL_TOLERANCE):
                    return False
            elif abs(v - prev) > NORMAL_STEP:
                return False
        if k in fixed:
            return v == 0
        return True

    def search(idx):
        if idx == len(lines):
            return True
        k = lines[idx]
        options = list(range(-MAX_SHIFT, MAX_SHIFT + 1))
        rng.shuffle(options)
        # Prefer a real offset most of the time, so the streets visibly wander
        options.sort(key=lambda v: 0 if (v != 0 and rng.random() < 0.8) else 1)
        for v in options:
            if allowed(k, v):
                values[k] = v
                if search(idx + 1):
                    return True
                del values[k]
        return False

    if not search(0):
        return None
    return {k: values[k] for k in lines if values[k] != 0}


def solve(seed=31, tries=80):
    """The offsets with the most movement among `tries` seeds. Each seed gives one layout per axis that
    satisfies every rule: pinned streets stay on the grid, a special block only widens (34 to 36 m), and
    any other block is 30 to 38 m."""
    best = None
    best_score = -1.0
    for n in range(tries):
        x = _solve_axis("x", FIXED_X, seed + n)
        z = _solve_axis("z", FIXED_Z, seed + 1000 + n)
        if x is None or z is None:
            continue
        score = sum(abs(v) for v in x.values()) + sum(abs(v) for v in z.values())
        if score > best_score:
            best_score = score
            best = {"x": x, "z": z}
    if best is None:
        raise SystemExit("no street layout satisfies the rules")
    return best


def gd_dict(name, table, comment):
    items = ", ".join(f"{k}: {float(v)!r}" for k, v in sorted(table.items()))
    return f"{comment}\nconst {name} := {{{items}}}"


if __name__ == "__main__":
    t = solve()
    print(gd_dict("X_SHIFT", t["x"], "## Offsets (m) of the north-south streets, by street index; a street not listed is on the grid."))
    print(gd_dict("Z_SHIFT", t["z"], "## Offsets (m) of the east-west streets, by street index; a street not listed is on the grid."))
