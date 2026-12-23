<!-- agentic-engineering:skills:start (managed by apify-commons/agentic-engineering-setup.sh) -->
## Agent skills

Skills live in `.agents/skills`, and `.claude/skills` is a symlink to it.
`.agents/skills.yaml` lists them: the pstack skills (start with `poteto-mode`,
which picks the right workflow for a task), the `pdlc-*` product development
skills, and `ponytail-review` for reviewing a change before a PR.

The skills come from git repos pinned as submodules in `.agents/skills-repos`,
which `git clone --recurse-submodules` leaves out. After cloning, and after editing `.agents/skills.yaml`, run
`.agents/install-skills.sh`. Don't edit files under `.agents/skills-repos`:
change a source's `ref` in `.agents/skills.yaml` instead. A skill made for this
repo alone goes in `.agents/skills/<name>/SKILL.md` as a normal folder.
Skills that need per-repo settings (the `pdlc-*` skills) keep them under
`config:` in `.agents/skills.yaml`, which is committed.
<!-- agentic-engineering:skills:end -->
