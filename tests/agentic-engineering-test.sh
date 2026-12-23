#!/usr/bin/env bash
# Tests agentic-engineering-setup.sh and install-skills.sh against local git
# repos standing in for the skills repos. Run: tests/agentic-engineering-test.sh
set -euo pipefail

here=$(cd "$(dirname "$0")/.." && pwd)
setup="$here/agentic-engineering-setup.sh"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

# Local file:// submodules need this since git 2.38.
export GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=protocol.file.allow GIT_CONFIG_VALUE_0=always
export GIT_AUTHOR_NAME=test GIT_AUTHOR_EMAIL=test@example.com
export GIT_COMMITTER_NAME=test GIT_COMMITTER_EMAIL=test@example.com

failures=0
pass() { echo "ok   - $1"; }
fail() { echo "FAIL - $1"; failures=$((failures + 1)); }
check() { local desc=$1; shift; if "$@" >/dev/null 2>&1; then pass "$desc"; else fail "$desc"; fi; }
refute() { local desc=$1; shift; if "$@" >/dev/null 2>&1; then fail "$desc"; else pass "$desc"; fi; }

make_source() { # dir, then skill folders (relative paths)
  local dir=$1; shift
  git init -q -b main "$dir"
  for skill in "$@"; do
    mkdir -p "$dir/$skill"
    printf -- '---\nname: %s\n---\n' "$(basename "$skill")" >"$dir/$skill/SKILL.md"
  done
  mkdir -p "$dir/skills/not-a-skill" && echo x >"$dir/skills/not-a-skill/README.md"
  git -C "$dir" add -A && git -C "$dir" commit -qm init
}
head_of() { git -C "$1" rev-parse HEAD; }

make_source "$work/pstack" skills/alpha skills/beta skills/gamma
make_source "$work/pdlc" skills/pdlc-one skills/pdlc-two skills/other
make_source "$work/pony" deep/skills/pony-review deep/skills/pony-other
# A source with its own submodule that a clone can't reach, like
# sathish316/skills' resources/ submodules.
git -C "$work/pdlc" config -f .gitmodules submodule.resources/private.path resources/private
git -C "$work/pdlc" config -f .gitmodules submodule.resources/private.url "file://$work/does-not-exist"
git -C "$work/pdlc" update-index --add --cacheinfo "160000,$(git -C "$work/pdlc" rev-parse HEAD),resources/private"
git -C "$work/pdlc" add .gitmodules && git -C "$work/pdlc" commit -qm "unreachable submodule"

write_yml() { # file, pstack include, with pony (yes/no)
  {
    echo "sources:"
    echo "  - name: pstack"
    echo "    url: file://$work/pstack"
    echo "    ref: $(head_of "$work/pstack") # pinned"
    echo "    path: skills"
    echo "    include:"
    echo "      - \"$2\""
    echo "    exclude:"
    echo "      - gamma"
    echo ""
    echo "  # comment between sources"
    echo "  - name: pdlc"
    echo "    url: 'file://$work/pdlc'"
    echo "    ref: $(head_of "$work/pdlc")"
    echo "    path: skills"
    echo "    include:"
    echo "      - pdlc-*"
    if [ "$3" = yes ]; then
      echo "  - name: pony"
      echo "    url: file://$work/pony"
      echo "    ref: $(head_of "$work/pony")"
      echo "    path: deep/skills"
      echo "    include:"
      echo "      - pony-review"
    fi
  } >"$1"
}

# A target repo with an existing CLAUDE.md and a skill in a real .claude/skills folder.
target="$work/app"
git init -q -b main "$target"
echo "# app notes" >"$target/CLAUDE.md"
mkdir -p "$target/.claude/skills/local-skill"
echo "---" >"$target/.claude/skills/local-skill/SKILL.md"
git -C "$target" add -A && git -C "$target" commit -qm init

write_yml "$work/skills.yaml" "*" yes
echo "# first run"
"$setup" --skills "$work/skills.yaml" "$target"
cd "$target"

check "alpha is linked" test -f .agents/skills/alpha/SKILL.md
check "beta is linked" test -f .agents/skills/beta/SKILL.md
refute "excluded gamma is not linked" test -e .agents/skills/gamma
refute "folder without SKILL.md is not linked" test -e .agents/skills/not-a-skill
check "pdlc-one is linked" test -f .agents/skills/pdlc-one/SKILL.md
refute "non-pdlc skill is not linked" test -e .agents/skills/other
check "pony-review is linked" test -f .agents/skills/pony-review/SKILL.md
refute "pony-other is not linked" test -e .agents/skills/pony-other
check "links are relative" test "$(readlink .agents/skills/alpha)" = ../skills-repos/pstack/skills/alpha
check ".claude/skills links to .agents/skills" test "$(readlink .claude/skills)" = ../.agents/skills
check "local skill moved to .agents/skills" test -f .agents/skills/local-skill/SKILL.md
check "skill visible through .claude/skills" test -f .claude/skills/pdlc-two/SKILL.md
check "CLAUDE.md links to AGENTS.md" test "$(readlink CLAUDE.md)" = AGENTS.md
check "AGENTS.md keeps the old CLAUDE.md text" grep -q "# app notes" AGENTS.md
check "AGENTS.md has the skills section" grep -q "## Agent skills" AGENTS.md
check "submodule pinned" test "$(git -C .agents/skills-repos/pstack rev-parse HEAD)" = "$(head_of "$work/pstack")"
check "submodule is shallow" test "$(git config -f .gitmodules submodule..agents/skills-repos/pstack.shallow)" = true
check "installer copied" test -x .agents/install-skills.sh
check "nothing left unstaged" test -z "$(git status --porcelain | grep -v "^[AMDRT] " || true)"
git commit -qm "agentic setup"

echo "# second run is idempotent"
"$setup" "$target" >/dev/null
check "one skills section after rerun" test "$(grep -c '## Agent skills' AGENTS.md)" = 1
check "second run changes nothing" test -z "$(git status --porcelain)"

echo "# a config: section for the skills is left alone"
printf 'config:\n  pdlc-one:\n    isolation: worktree\n    branch:\n      prefix: null\n' >>.agents/skills.yaml
.agents/install-skills.sh >/dev/null
check "installer accepts a config: section" grep -q 'isolation: worktree' .agents/skills.yaml
check "skills unchanged with a config: section" test -f .agents/skills/pony-review/SKILL.md
git commit -qm "pdlc config"

echo "# recursive clone"
check "git clone --recurse-submodules works" git clone -q --recurse-submodules "$target" "$work/recursive"
check "skills submodules marked update = none" test "$(git config -f .gitmodules submodule..agents/skills-repos/pdlc.update)" = none
(cd "$work/recursive" && .agents/install-skills.sh >/dev/null)
check "recursive clone gets skills after install" test -f "$work/recursive/.claude/skills/pdlc-one/SKILL.md"
check "recursive clone stays clean" test -z "$(git -C "$work/recursive" status --porcelain)"

echo "# fresh clone"
git clone -q "$target" "$work/clone"
(cd "$work/clone" && .agents/install-skills.sh >/dev/null)
check "clone gets skills after install" test -f "$work/clone/.claude/skills/pony-review/SKILL.md"
check "clone stays clean" test -z "$(git -C "$work/clone" status --porcelain)"

echo "# removing skills and a source"
write_yml .agents/skills.yaml "alpha" no
.agents/install-skills.sh >/dev/null
check "alpha still linked" test -f .agents/skills/alpha/SKILL.md
refute "beta removed" test -e .agents/skills/beta
refute "pony-review removed" test -e .agents/skills/pony-review
refute "pony submodule removed" test -e .agents/skills-repos/pony
refute "pony gone from .gitmodules" grep -q pony .gitmodules
check "local skill kept" test -f .agents/skills/local-skill/SKILL.md
git commit -qm "fewer skills"

echo "# moving a pin"
mkdir -p "$work/pstack/skills/delta" && echo "---" >"$work/pstack/skills/delta/SKILL.md"
git -C "$work/pstack" add -A && git -C "$work/pstack" commit -qm delta
write_yml .agents/skills.yaml "*" no
.agents/install-skills.sh >/dev/null
check "new pin checked out" test "$(git -C .agents/skills-repos/pstack rev-parse HEAD)" = "$(head_of "$work/pstack")"
check "new skill from the new pin" test -f .agents/skills/delta/SKILL.md
check "new pin staged" test -n "$(git diff --cached -- .agents/skills-repos/pstack)"
git commit -qm "new pin"

echo "# errors"
cp .agents/skills.yaml "$work/good.yml"
sed 's/^\(    ref: \)\([0-9a-f]\{7\}\).*/\1\2/' "$work/good.yml" >.agents/skills.yaml
refute "short ref rejected" .agents/install-skills.sh
sed 's/pdlc-\*/pdlc-missing/' "$work/good.yml" >.agents/skills.yaml
refute "include with no match rejected" .agents/install-skills.sh
pdlc_old=$(head_of "$work/pdlc")
mkdir -p "$work/pdlc/skills/alpha" && echo "---" >"$work/pdlc/skills/alpha/SKILL.md"
git -C "$work/pdlc" add -A && git -C "$work/pdlc" commit -qm clash
sed "s/pdlc-\\*/\"*\"/; s/$pdlc_old/$(head_of "$work/pdlc")/" "$work/good.yml" >.agents/skills.yaml
refute "same skill from two sources rejected" .agents/install-skills.sh
printf 'sources:\n  - name: x\n    colour: red\n' >.agents/skills.yaml
refute "unknown key rejected" .agents/install-skills.sh

echo
if [ "$failures" -gt 0 ]; then echo "$failures failed"; exit 1; fi
echo "all passed"
