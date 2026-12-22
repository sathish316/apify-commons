#!/usr/bin/env bash
# Offline tests for agentic-engineering-setup.sh and install-skills.sh.
# Builds throwaway skills repos and a target repo in a temp folder.
#   tests/test-agentic-engineering.sh
set -euo pipefail
export LC_ALL=C

HERE=$(cd "$(dirname "$0")/.." && pwd)
SETUP="$HERE/agentic-engineering-setup.sh"
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT

# local file:// submodules, a fixed identity, no user config
export GIT_CONFIG_GLOBAL="$WORK/gitconfig" GIT_CONFIG_NOSYSTEM=1
git config --global user.name test
git config --global user.email test@example.com
git config --global init.defaultBranch main
git config --global protocol.file.allow always

PASS=0
ok()   { PASS=$((PASS + 1)); echo "ok - $*"; }
fail() { echo "FAIL - $*" >&2; exit 1; }
assert()      { local m="$1"; shift; if "$@"; then ok "$m"; else fail "$m"; fi; }
assert_not()  { local m="$1"; shift; if "$@"; then fail "$m"; else ok "$m"; fi; }
quiet()       { "$@" > /dev/null 2>&1; }

make_skill() { mkdir -p "$1/$2"; printf -- '---\nname: %s\ndescription: test skill %s\n---\nbody\n' "$2" "$2" > "$1/$2/SKILL.md"; }

# source repo "alpha": skills under skills/
mkdir -p "$WORK/alpha" && cd "$WORK/alpha" && git init -q
make_skill skills one; make_skill skills two; make_skill skills pdlc-a; make_skill skills pdlc-b
mkdir -p skills/not-a-skill
git add -A && git commit -qm "alpha v1"
ALPHA1=$(git rev-parse HEAD)
make_skill skills three
git add -A && git commit -qm "alpha v2"
ALPHA2=$(git rev-parse HEAD)

# source repo "beta": skills at nested path, copy mode
mkdir -p "$WORK/beta" && cd "$WORK/beta" && git init -q
make_skill deep/skills cfgskill; make_skill deep/skills other
git add -A && git commit -qm "beta v1"
BETA1=$(git rev-parse HEAD)

write_yml() {
  cat > "$1" <<EOF
# test skills
version: 1
sources:
  alpha:
    url: $WORK/alpha
    ref: $ALPHA1
    path: skills
    mode: link
  beta:
    url: "$WORK/beta"
    ref: $BETA1
    path: deep/skills/
    mode: copy   # copies
skills:
  core:
    - alpha/one
    - alpha/pdlc-*
  extra:
  - beta/cfgskill
EOF
}
write_yml "$WORK/skills.yml"

# target repo with an existing CLAUDE.md and a hand-written .claude/skills skill
mkdir -p "$WORK/target" && cd "$WORK/target" && git init -q
printf '# Target\n\nExisting instructions.\n' > CLAUDE.md
make_skill .claude/skills local-skill
git add -A && git commit -qm init

"$SETUP" --skills-yml "$WORK/skills.yml" "$WORK/target" > "$WORK/out1" 2>&1 || { cat "$WORK/out1"; fail "setup run 1"; }
cd "$WORK/target"

assert "AGENTS.md has the old CLAUDE.md text" grep -q "Existing instructions." AGENTS.md
assert "AGENTS.md has the skills section" grep -q "agentic-engineering:skills" AGENTS.md
assert "CLAUDE.md is a symlink to AGENTS.md" test "$(readlink CLAUDE.md)" = AGENTS.md
assert ".claude/skills is a symlink to ../.agents/skills" test "$(readlink .claude/skills)" = ../.agents/skills
assert "hand-written skill moved to .agents/skills" test -f .agents/skills/local-skill/SKILL.md
assert "skills reachable through .claude/skills" test -f .claude/skills/one/SKILL.md
assert "linked skill is a relative symlink" test "$(readlink .agents/skills/one)" = ../skills-repos/alpha/skills/one
assert "glob installs pdlc-a" test -L .agents/skills/pdlc-a
assert "glob installs pdlc-b" test -L .agents/skills/pdlc-b
assert_not "unselected skill not installed" test -e .agents/skills/two
assert_not "pinned ref hides newer skill" test -e .agents/skills/three
assert "copy-mode skill is a real folder" test -d .agents/skills/cfgskill -a ! -L .agents/skills/cfgskill
assert "submodule alpha pinned" test "$(git -C .agents/skills-repos/alpha rev-parse HEAD)" = "$ALPHA1"
assert "submodule registered" quiet git config -f .gitmodules submodule..agents/skills-repos/beta.path
assert "install script copied" test -x .agents/install-skills.sh
assert "managed list excludes hand-written skill" test "$(grep -c local-skill .agents/skills/.managed)" = 0
assert "check reports in sync" quiet .agents/install-skills.sh --check
.agents/install-skills.sh --check > "$WORK/check" || true
assert "check lists unselected skills" grep -q "available, not selected: alpha/two" "$WORK/check"

git commit -qm "agentic setup"

# rerun is a no-op
"$SETUP" "$WORK/target" > "$WORK/out2" 2>&1 || { cat "$WORK/out2"; fail "setup run 2"; }
assert "second run changes nothing" test -z "$(git status --porcelain)"

# per-repo config in a copied skill survives reinstall
echo "key: value" > .agents/skills/cfgskill/config.yaml
echo "changed" >> .agents/skills/cfgskill/SKILL.md
.agents/install-skills.sh > /dev/null
assert "config.yaml kept" grep -q "key: value" .agents/skills/cfgskill/config.yaml
assert "copied SKILL.md restored from source" test "$(grep -c changed .agents/skills/cfgskill/SKILL.md)" = 0
git add -A && git commit -qm "config"

# removing a skill and a source from skills.yml removes them
awk '!/alpha\/one/' .agents/skills.yml > "$WORK/y" && cat "$WORK/y" > .agents/skills.yml
awk 'BEGIN{skip=0} /^  beta:/{skip=1;next} skip && /^    /{next} {skip=0} !/beta\/cfgskill/' .agents/skills.yml > "$WORK/y" && cat "$WORK/y" > .agents/skills.yml
.agents/install-skills.sh > "$WORK/out3" 2>&1 || { cat "$WORK/out3"; fail "install after removal"; }
assert_not "dropped skill removed" test -e .agents/skills/one
assert_not "dropped source's skill removed" test -e .agents/skills/cfgskill
assert_not "dropped source's submodule removed" test -e .agents/skills-repos/beta
assert_not "dropped source gone from .gitmodules" quiet git config -f .gitmodules submodule..agents/skills-repos/beta.path
assert "hand-written skill untouched" test -f .agents/skills/local-skill/SKILL.md
assert "other skills still there" test -L .agents/skills/pdlc-a

# --update moves to the latest commit and rewrites ref
awk '{print} /- alpha\/pdlc-\*/{print "    - alpha/three"}' .agents/skills.yml > "$WORK/y" && cat "$WORK/y" > .agents/skills.yml
assert_not "selecting a skill missing at the pinned ref fails" quiet .agents/install-skills.sh
.agents/install-skills.sh --update alpha > "$WORK/out4" 2>&1 || { cat "$WORK/out4"; fail "update"; }
assert "ref rewritten in skills.yml" grep -q "ref: $ALPHA2" .agents/skills.yml
assert "submodule moved to latest" test "$(git -C .agents/skills-repos/alpha rev-parse HEAD)" = "$ALPHA2"
assert "new skill installed" test -L .agents/skills/three
git add -A && git commit -qm "update"

# a fresh clone gets working skills from install-skills.sh
git clone -q "$WORK/target" "$WORK/clone"
cd "$WORK/clone"
assert_not "skills dangle before install" test -f .agents/skills/three/SKILL.md
.agents/install-skills.sh > /dev/null 2>&1
assert "skills resolve after install" test -f .claude/skills/three/SKILL.md
assert "clone is clean after install" test -z "$(git status --porcelain)"

# a hand-written skill with the same name as a selected one is not overwritten
cd "$WORK/target"
make_skill .agents/skills two
printf '    - alpha/two\n' >> .agents/skills.yml
assert_not "name clash with a hand-written skill fails" quiet .agents/install-skills.sh
assert "hand-written clash left alone" test -f .agents/skills/two/SKILL.md -a ! -L .agents/skills/two

echo "all $PASS checks passed"
