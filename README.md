# apify-commons

Code shared by the APIfy repos.

## Agentic engineering setup

`agentic-engineering-setup.sh` sets up agent skills in a repo, the same way in
every APIfy repo:

| Path | What it is |
| --- | --- |
| `.agents/skills.yml` | The skills to install. Starts as the opinionated default in [`agentic-engineering/skills.yml`](agentic-engineering/skills.yml); edit it per repo. |
| `.agents/skills-repos/<source>` | Each skills repo as a shallow git submodule, pinned to the commit in `skills.yml`. |
| `.agents/install-skills.sh` | Adds or updates the submodules, links the selected skills into `.agents/skills`, and removes skills and submodules that `skills.yml` no longer lists. |
| `.agents/skills/` | One folder per skill: links into `.agents/skills-repos` (or copies, for a source with `mode: copy`), plus any skill written for the repo itself. |
| `.claude/skills` | Symlink to `../.agents/skills`. |
| `AGENTS.md` | Instructions for agents, with an "Agent skills" section the script keeps up to date. `CLAUDE.md` is a symlink to it. |

The default `skills.yml` installs:

- every skill in [michael-denyer/pstack-claude](https://github.com/michael-denyer/pstack-claude) (69 at v1.0.1; start with `poteto-mode`),
- the `pdlc-*` skills in [sathish316/skills](https://github.com/sathish316/skills) (6), copied rather than linked because they keep per-repo settings in `.agents/skills/<skill>/config.yaml` (kept across reinstalls),
- `ponytail-review` from [DietrichGebert/ponytail](https://github.com/DietrichGebert/ponytail).

### Set up a repo

```sh
git clone https://github.com/sathish316/apify-commons.git ~/src/apify-commons
cd path/to/repo
~/src/apify-commons/agentic-engineering-setup.sh
git status   # changes are staged, not committed
git commit -m "Set up agentic engineering skills"
```

Options: `--skills FILE` uses another skills list, and a path argument sets up a
repo other than the current directory. Running it again is safe: it keeps the
repo's `skills.yml`, refreshes `install-skills.sh` and the AGENTS.md section,
and reinstalls the skills.

If the repo has a `CLAUDE.md` and no `AGENTS.md`, it is renamed to `AGENTS.md`.
Otherwise a new `AGENTS.md` is written from a template whose TODO sections
describe the repo; fill them in before committing.

### After cloning a set-up repo, or editing its skills.yml

```sh
.agents/install-skills.sh
```

To update a skills repo, change its `ref` in `.agents/skills.yml` to a newer
commit and run the installer. It needs only git, bash and awk.

### Tests

```sh
tests/agentic-engineering-test.sh
```
