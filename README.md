# apify-commons

Shared code for the APIfy repos.

## Agentic engineering setup

`agentic-engineering-setup.sh` gives a repo the same agent skills and agent
instructions as the other APIfy repos. Run it from a checkout of this repo:

```sh
git clone https://github.com/sathish316/apify-commons.git
cd path/to/some-apify-repo
path/to/apify-commons/agentic-engineering-setup.sh
git commit -m "Add agentic engineering setup"
```

It sets up, in the target repo:

| Path | What it is |
| --- | --- |
| `.agents/skills.yml` | Which skills the repo uses, grouped by category, and which commit of each skills repo they come from. Starts as the opinionated [`agentic-engineering/skills.yml`](agentic-engineering/skills.yml). |
| `.agents/skills-repos/<name>` | One git submodule per skills repo, pinned to the `ref` in `skills.yml`. |
| `.agents/install-skills.sh` | Installs the skills in `skills.yml` into `.agents/skills`. Removes skills you drop from `skills.yml`. |
| `.agents/skills/` | The installed skills, plus any skill written for this repo. |
| `.claude/skills` | Symlink to `../.agents/skills`, so Claude Code finds the skills. |
| `AGENTS.md` | Agent instructions for the repo. An existing `CLAUDE.md` becomes `AGENTS.md`. |
| `CLAUDE.md` | Symlink to `AGENTS.md`. |

The opinionated skills are:

- every skill in [michael-denyer/pstack-claude](https://github.com/michael-denyer/pstack-claude) (`plugins/pstack/skills`), linked from the submodule
- the `pdlc-*` skills from [sathish316/skills](https://github.com/sathish316/skills), copied so each repo can keep its own `config.yaml` beside them
- `ponytail-review` from [DietrichGebert/ponytail](https://github.com/DietrichGebert/ponytail), linked

Only skills are installed. pstack's subagents and its SessionStart hook come
with its Claude Code plugin, which this setup does not install.

### Day to day, in a repo that has been set up

```sh
.agents/install-skills.sh            # after cloning, or after editing .agents/skills.yml
.agents/install-skills.sh --update   # move every skills repo to its latest commit and pin it
.agents/install-skills.sh --check    # show drift and skills that are available but not selected
```

The skill links and copies are committed, but the links resolve only once
`.agents/install-skills.sh` has checked out the submodules. Prefer it to
`git clone --recurse-submodules`: sathish316/skills has submodules of its own,
which the install script does not fetch.

Run the setup script again to pick up a newer `install-skills.sh`; it keeps the
repo's own `skills.yml`.

### Tests

```sh
tests/test-agentic-engineering.sh
```

The tests build throwaway skills repos locally and need no network.
