#!/usr/bin/env bash
# Sets up agentic engineering in a git repo:
#   - .agents/skills.yaml           the skills to install (opinionated default from
#                                  agentic-engineering/skills.yaml, kept if present)
#   - .agents/install-skills.sh    installs them: skills repos as pinned git
#                                  submodules in .agents/skills-repos, skills
#                                  linked into .agents/skills
#   - .claude/skills               symlink to ../.agents/skills
#   - AGENTS.md                    with CLAUDE.md as a symlink to it, and an
#                                  "Agent skills" section kept up to date
# Changes are staged, not committed. Safe to run again: it refreshes
# install-skills.sh and the AGENTS.md section and reinstalls the skills.
#
# Usage: agentic-engineering-setup.sh [--skills FILE] [REPO_DIR]
#   --skills FILE  use FILE as .agents/skills.yaml, replacing the repo's copy
#   REPO_DIR       repo to set up (default: the current directory)

set -euo pipefail

here=$(cd "$(dirname "$0")" && pwd)
kit="$here/agentic-engineering"

die() { echo "agentic-engineering-setup: $*" >&2; exit 1; }
say() { echo "agentic-engineering-setup: $*"; }

skills_file=""
target="."
while [ $# -gt 0 ]; do
  case "$1" in
    --skills) [ $# -ge 2 ] || die "--skills needs a file"; skills_file=$2; shift 2 ;;
    -h | --help) sed -n '2,19p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    -*) die "unknown option $1" ;;
    *) target=$1; shift ;;
  esac
done
if [ -n "$skills_file" ]; then
  [ -f "$skills_file" ] || die "$skills_file not found"
  skills_file=$(cd "$(dirname "$skills_file")" && pwd)/$(basename "$skills_file")
fi

cd "$target" || die "cannot cd to $target"
root=$(git rev-parse --show-toplevel 2>/dev/null) || die "$target is not inside a git repository"
cd "$root"
repo_name=$(basename "$root")

# Check everything before changing anything.
if [ -e .claude/skills ] && [ ! -L .claude/skills ]; then
  for entry in .claude/skills/*; do
    [ -e "$entry" ] || continue
    [ ! -e ".agents/skills/$(basename "$entry")" ] ||
      die ".claude/skills/$(basename "$entry") also exists in .agents/skills; keep one of them and run again"
  done
fi
if [ -f CLAUDE.md ] && [ ! -L CLAUDE.md ] && [ -f AGENTS.md ] && [ ! -L AGENTS.md ] &&
  ! cmp -s CLAUDE.md AGENTS.md; then
  die "AGENTS.md and CLAUDE.md are both files with different text; merge CLAUDE.md into AGENTS.md, delete CLAUDE.md and run again"
fi
if [ -L AGENTS.md ]; then
  die "AGENTS.md is a symlink; make it a file (CLAUDE.md will link to it) and run again"
fi

# 1. Skills list and installer.
mkdir -p .agents
if [ -f .agents/skills.yml ] && [ ! -e .agents/skills.yaml ]; then
  git mv .agents/skills.yml .agents/skills.yaml 2>/dev/null || mv .agents/skills.yml .agents/skills.yaml
  say "renamed .agents/skills.yml to .agents/skills.yaml"
fi
if [ -n "$skills_file" ]; then
  cp "$skills_file" .agents/skills.yaml
  say "copied $skills_file to .agents/skills.yaml"
elif [ ! -f .agents/skills.yaml ]; then
  cp "$kit/skills.yaml" .agents/skills.yaml
  say "added the default .agents/skills.yaml"
else
  say "keeping the existing .agents/skills.yaml"
fi
cp "$kit/install-skills.sh" .agents/install-skills.sh
chmod +x .agents/install-skills.sh
git add .agents/skills.yaml .agents/install-skills.sh

# 2. Move skills that were only in .claude/skills, then point .claude/skills at .agents/skills.
mkdir -p .agents/skills .claude
if [ -e .claude/skills ] && [ ! -L .claude/skills ]; then
  for entry in .claude/skills/*; do
    [ -e "$entry" ] || continue
    say "moving $entry to .agents/skills"
    mv "$entry" .agents/skills/
  done
  rmdir .claude/skills 2>/dev/null || die ".claude/skills still has hidden files; move them and run again"
  git add -A -- .claude/skills .agents/skills
fi
if [ "$(readlink .claude/skills 2>/dev/null)" != "../.agents/skills" ]; then
  ln -sfn ../.agents/skills .claude/skills
  say "linked .claude/skills to .agents/skills"
fi
git add .claude/skills

# 3. Install the skills.
.agents/install-skills.sh

# 4. AGENTS.md, with CLAUDE.md linked to it.
if [ ! -e AGENTS.md ]; then
  if [ -f CLAUDE.md ] && [ ! -L CLAUDE.md ]; then
    git mv CLAUDE.md AGENTS.md 2>/dev/null || mv CLAUDE.md AGENTS.md
    say "renamed CLAUDE.md to AGENTS.md"
  else
    sed "s/__REPO_NAME__/$repo_name/" "$kit/AGENTS.md.template" >AGENTS.md
    say "wrote AGENTS.md from the template; fill in its TODO sections"
  fi
fi
section="$kit/AGENTS-skills-section.md"
if grep -q '<!-- agentic-engineering:skills:start' AGENTS.md; then
  awk -v section="$section" '
    /<!-- agentic-engineering:skills:start/ { while ((getline line < section) > 0) print line; skip = 1; next }
    /<!-- agentic-engineering:skills:end -->/ { skip = 0; next }
    !skip { print }
  ' AGENTS.md >AGENTS.md.tmp
  mv AGENTS.md.tmp AGENTS.md
else
  { echo; cat "$section"; } >>AGENTS.md
fi
if [ "$(readlink CLAUDE.md 2>/dev/null)" != "AGENTS.md" ]; then
  rm -f CLAUDE.md
  ln -s AGENTS.md CLAUDE.md
  say "linked CLAUDE.md to AGENTS.md"
fi
git add AGENTS.md CLAUDE.md

say "done; review the staged changes with 'git status' and commit them"
