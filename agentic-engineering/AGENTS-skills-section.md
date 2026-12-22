<!-- agentic-engineering:skills:start (managed by apify-commons/agentic-engineering-setup.sh) -->
## Agent skills

Skills live in `.agents/skills`, and `.claude/skills` is a symlink to it.
`.agents/skills.yml` lists them: the pstack skills (start with `poteto-mode`,
which picks the right workflow for a task), the `pdlc-*` product development
skills, and `ponytail-review` for reviewing a change before a PR.

The skills come from git repos pinned as submodules in `.agents/skills-repos`.
Most are symlinks into them; the `pdlc-*` skills are copies, so each can keep
this repo's settings in its own `config.yaml`, which is committed. After cloning, and after editing `.agents/skills.yml`, run
`.agents/install-skills.sh`. Don't edit files under `.agents/skills-repos`:
change a source's `ref` in `.agents/skills.yml` instead. A skill made for this
repo alone goes in `.agents/skills/<name>/SKILL.md` as a normal folder.
<!-- agentic-engineering:skills:end -->
