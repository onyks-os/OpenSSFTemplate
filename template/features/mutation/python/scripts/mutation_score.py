#!/usr/bin/env python3
"""Turn `mutmut results --all true` into a score per module, and enforce a floor.

    scripts/mutation_score.py mutants/results.txt --floor 50

The score is killed / (killed + not caught). A mutant no test reaches counts as
not caught. Prints a Markdown table; exits 1 below the floor, or when there is
no mutant at all, which means the run is broken rather than perfect.

Handle a survivor in one of three ways: a test on observable behaviour that
kills it; `# pragma: no mutate` with the reason, if the mutant changes nothing
observable; or deleting the code, if nothing needs it. `mutmut show <name>`
prints its diff.
"""

from __future__ import annotations

import argparse
import re
import sys
from collections import defaultdict
from pathlib import Path

CAUGHT = {"killed", "timeout", "segfault", "caught by type check"}
IGNORED = {"skipped"}


def main() -> int:
    parser = argparse.ArgumentParser(description="Score a mutmut run.")
    parser.add_argument("results", type=Path)
    parser.add_argument("--floor", type=float, required=True)
    args = parser.parse_args()

    modules: dict[str, list[int]] = defaultdict(lambda: [0, 0])
    for line in args.results.read_text().splitlines():
        # pkg.module.x_function__mutmut_3: survived
        match = re.fullmatch(r"\s*(\S+)\.\S+__mutmut_\d+: (.+)", line)
        if match and match[2] not in IGNORED:
            modules[match[1]][match[2] not in CAUGHT] += 1

    print("| Module | Caught | Not caught | Score |\n| :-- | --: | --: | --: |")
    for name, (caught, missed) in sorted(modules.items()):
        print(f"| `{name}` | {caught} | {missed} | {100 * caught / (caught + missed):.1f} % |")
    caught = sum(c for c, _ in modules.values())
    total = caught + sum(m for _, m in modules.values())
    if not total:
        print("\nNo mutants found: the run did not work.")
        return 1
    score = 100 * caught / total
    print(f"\n**{score:.1f} %** of {total} mutants caught; the floor is {args.floor:g} %.")
    return score < args.floor


if __name__ == "__main__":
    sys.exit(main())
