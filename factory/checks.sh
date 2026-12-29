#!/usr/bin/env bash
# The repo's checks. Exit 0 only when the branch is fit to review.
#
# The gate runs this script from the main checkout with the job's worktree as
# the working directory. Keep it fast, deterministic and non-interactive: no
# watch modes, no prompts, nothing that rewrites files.
#
# This repo is a collection of independent video projects under src/ with no
# shared build, so the checks are repo-wide and need no installs:
#   1. every JSON file in the repo parses (tsconfig*.json and *.jsonc allow comments, so they are skipped);
#   2. every Python file parses (no bytecode is written);
#   3. every relative link and image in README.md points to a file that exists.
set -euo pipefail

python3 -I - <<'PY'
import ast, json, os, re, sys
from pathlib import Path

SKIP_DIRS = {".git", "node_modules", ".venv", "venv", "__pycache__", ".worktrees",
             "dist", "build", ".next", ".wrangler", ".godot"}
errors = []

def files(suffix):
    for root, dirs, names in os.walk("."):
        dirs[:] = [d for d in dirs if d not in SKIP_DIRS]
        for n in names:
            if n.endswith(suffix):
                yield Path(root, n)

n_json = 0
for p in files(".json"):
    if p.name.startswith("tsconfig"):
        continue
    n_json += 1
    try:
        json.loads(p.read_text(encoding="utf-8"))
    except Exception as e:
        errors.append(f"{p}: invalid JSON: {e}")

n_py = 0
for p in files(".py"):
    n_py += 1
    try:
        ast.parse(p.read_text(encoding="utf-8"), filename=str(p))
    except SyntaxError as e:
        errors.append(f"{p}:{e.lineno}: Python syntax error: {e.msg}")

readme = Path("README.md").read_text(encoding="utf-8")
links = re.findall(r"\]\(([^)\s]+)\)", readme)
n_links = 0
for target in links:
    if re.match(r"^[a-z]+:", target) or target.startswith("#"):
        continue
    n_links += 1
    path = target.split("#", 1)[0]
    if path and not Path(path).exists():
        errors.append(f"README.md: link target does not exist: {target}")

for e in errors:
    print(e, file=sys.stderr)
print(f"checked {n_json} JSON files, {n_py} Python files, {n_links} README links: "
      f"{len(errors)} problem(s)")
sys.exit(1 if errors else 0)
PY
