#!/usr/bin/env bash
# Sets up agentic engineering in a git repository:
#
#   1-2. skills repos (pstack-claude, sathish316/skills pdlc-*, ponytail-review)
#        as git submodules in .agents/skills-repos, pinned in .agents/skills.yml
#   3.   .agents/install-skills.sh, which installs the skills in skills.yml
#   5.   .agents/skills, with .claude/skills a symlink to it
#   6.   AGENTS.md, with CLAUDE.md a symlink to it
#
# Usage, from a checkout of sathish316/apify-commons:
#   ./agentic-engineering-setup.sh [--skills-yml FILE] [TARGET_REPO]
#
# TARGET_REPO defaults to the current directory. --skills-yml uses FILE instead
# of the opinionated agentic-engineering/skills.yml when the repo has no
# .agents/skills.yml yet. A repo that already has .agents/skills.yml keeps it.
#
# Safe to run again: it refreshes .agents/install-skills.sh and reinstalls
# skills. It stages its changes and never commits. Needs bash, git and awk.
set -euo pipefail

ME="agentic-engineering-setup.sh"
HERE=$(cd "$(dirname "$0")" && pwd)
KIT="$HERE/agentic-engineering"
die()  { echo "$ME: error: $*" >&2; exit 1; }
warn() { echo "$ME: warning: $*" >&2; }
info() { echo "$ME: $*"; }

SKILLS_YML="$KIT/skills.yml"
TARGET=.
while [ $# -gt 0 ]; do
  case "$1" in
    --skills-yml) [ $# -ge 2 ] || die "--skills-yml needs a file"
      SKILLS_YML=$(cd "$(dirname "$2")" && pwd)/$(basename "$2"); shift 2 ;;
    -h|--help) sed -n '2,19p' "$0"; exit 0 ;;
    -*) die "unknown option: $1" ;;
    *) TARGET="$1"; shift ;;
  esac
done
[ -f "$SKILLS_YML" ] || die "$SKILLS_YML not found"

cd "$TARGET"
ROOT=$(git rev-parse --show-toplevel 2>/dev/null) || die "$TARGET is not in a git repository"
cd "$ROOT"
[ "$ROOT" != "$HERE" ] || die "run this against another repository, not apify-commons itself"
REPO_NAME=$(basename "$ROOT")
info "setting up $ROOT"

# --- .agents ---------------------------------------------------------------
mkdir -p .agents/skills
cp "$KIT/install-skills.sh" .agents/install-skills.sh
chmod +x .agents/install-skills.sh
if [ -f .agents/skills.yml ]; then
  info "keeping existing .agents/skills.yml"
else
  cp "$SKILLS_YML" .agents/skills.yml
fi

# --- .claude/skills -> .agents/skills ---------------------------------------
if [ -L .claude/skills ]; then
  if [ "$(readlink .claude/skills)" != "../.agents/skills" ]; then
    warn ".claude/skills pointed to $(readlink .claude/skills); pointing it at ../.agents/skills"
    rm .claude/skills
  fi
elif [ -d .claude/skills ]; then
  # move hand-written skills into .agents/skills, then replace the folder
  for d in .claude/skills/* .claude/skills/.[!.]*; do
    [ -e "$d" ] || [ -L "$d" ] || continue
    n=$(basename "$d")
    [ ! -e ".agents/skills/$n" ] || die ".claude/skills/$n and .agents/skills/$n both exist; merge them by hand"
    info "moving .claude/skills/$n to .agents/skills/$n"
    if git ls-files --error-unmatch "$d" >/dev/null 2>&1; then git mv "$d" ".agents/skills/$n"; else mv "$d" ".agents/skills/$n"; fi
  done
  rmdir .claude/skills
fi
if [ ! -e .claude/skills ]; then
  mkdir -p .claude
  ln -s ../.agents/skills .claude/skills
fi

# --- AGENTS.md, CLAUDE.md -> AGENTS.md --------------------------------------
SKILLS_MARKER="<!-- agentic-engineering:skills -->"
if [ -L CLAUDE.md ] && [ "$(readlink CLAUDE.md)" = "AGENTS.md" ]; then
  :
elif [ -f CLAUDE.md ] && [ ! -L CLAUDE.md ] && [ ! -e AGENTS.md ]; then
  info "renaming CLAUDE.md to AGENTS.md"
  if git ls-files --error-unmatch CLAUDE.md >/dev/null 2>&1; then git mv CLAUDE.md AGENTS.md; else mv CLAUDE.md AGENTS.md; fi
elif [ -f CLAUDE.md ] && [ ! -L CLAUDE.md ] && [ -f AGENTS.md ]; then
  if ! cmp -s CLAUDE.md AGENTS.md; then
    warn "CLAUDE.md and AGENTS.md differ; appending CLAUDE.md to AGENTS.md, please tidy it"
    { printf '\n## From CLAUDE.md\n\n'; cat CLAUDE.md; } >> AGENTS.md
  fi
  git rm -q --cached CLAUDE.md 2>/dev/null || true
  rm CLAUDE.md
elif [ -e CLAUDE.md ] || [ -L CLAUDE.md ]; then
  warn "CLAUDE.md is a symlink to $(readlink CLAUDE.md); pointing it at AGENTS.md"
  rm CLAUDE.md
fi
if [ ! -e AGENTS.md ]; then
  info "creating AGENTS.md"
  sed "s/{{REPO_NAME}}/$REPO_NAME/g" "$KIT/AGENTS.md.template" > AGENTS.md
elif ! grep -qF "$SKILLS_MARKER" AGENTS.md; then
  info "adding an agent skills section to AGENTS.md"
  { printf '\n'; sed -n "/$SKILLS_MARKER/,\$p" "$KIT/AGENTS.md.template"; } >> AGENTS.md
fi
[ -L CLAUDE.md ] || ln -s AGENTS.md CLAUDE.md

git add -- .agents/install-skills.sh .agents/skills.yml .claude/skills AGENTS.md CLAUDE.md

# --- skills -----------------------------------------------------------------
.agents/install-skills.sh

info "done. Review 'git status', then commit, for example:"
info "  git commit -m 'Add agentic engineering setup: skills, AGENTS.md'"
info "After cloning, run .agents/install-skills.sh."
