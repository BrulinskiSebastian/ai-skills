# ai-skills

A personal, project-agnostic collection of software engineering skills. Install it once per machine and use it across local Codex projects. Skills authored here follow the [Agent Skills specification](https://agentskills.io/specification).

## Install on a new Mac

You need macOS 12 or later, Git, internet access for the initial download, and access to the private `BrulinskiSebastian/ai-skills` repository. The commands below use the GitHub CLI (`gh`).

1. Sign in with the GitHub account that has access. On a fresh machine, configure Git to use the GitHub CLI for HTTPS authentication.

   ```bash
   gh auth login --hostname github.com --web --git-protocol https
   gh auth setup-git --hostname github.com
   ```

2. Clone the repository into a folder you plan to keep. The example uses `~/Developer`.

   ```bash
   mkdir -p ~/Developer
   cd ~/Developer
   gh repo clone BrulinskiSebastian/ai-skills
   cd ai-skills
   ./scripts/install.sh
   ```

3. Open a local Codex chat and type `$` to check that `code-review`, `domain-modeling`, `grill-with-docs`, `grilling`, and `pr` are available. If `$grill-with-docs` reports that the `Skill` tool is unavailable, include `$grilling` and `$domain-modeling` directly in the same prompt and ask Codex to use them together.

For `code-review`, provide a Git base such as `origin/main` and point to a relevant issue or local specification if one exists. The skill expects the project's issue tracker to be documented. If it is missing, see [the author's setup instructions](https://github.com/mattpocock/skills/blob/fe3b143d813e0d9f0b22531e4e4c5f239745d643/skills/engineering/setup-matt-pocock-skills/SKILL.md) for tracker options, including local Markdown.

The installer links skill directories into `~/.agents/skills`. It keeps existing copies with matching contents and reports any same-name conflicts. To switch to the collection's version after a conflict, move the conflicting copy outside `~/.agents/skills` and rerun the installer. If you move the entire checkout, move the old links out of `~/.agents/skills` before reinstalling from the new location.

### Working agreements across projects

[AGENTS.md](AGENTS.md) defines the working agreements for this repository. The installer also copies it to `~/.codex/AGENTS.md`, or to the directory set by `CODEX_HOME`, for use across your local Codex projects.

When the existing file differs, choose **Overwrite** to use the repository version, **Skip** to keep your current rules, or **Append** to add the repository rules to the end of the file. Overwrite and Append save the previous contents as `AGENTS.md.backup.*` in the same directory. The installer leaves an identical file or an identical appended copy in place. If you have an older version of the repository rules, review the existing file before appending, since appending keeps all its current content.

Run the installer in a terminal to resolve a conflict. An active `AGENTS.override.md` takes precedence in Codex. The installer reports it and leaves it in place. Start a new local Codex session to load the instructions.

To try the installer with temporary destinations for both skills and instructions, run this from the checkout:

```bash
preview=$(mktemp -d)
CODEX_HOME="$preview/codex" ./scripts/install.sh --destination "$preview/skills"
```

## Update an existing installation

From the `ai-skills` checkout, pull the latest commit and run the installer again:

```bash
git pull --ff-only
./scripts/install.sh
```

Changes to an already linked original skill are available through its link. Rerunning the installer links new skills and switches managed links to newly pinned versions. Downloaded third-party skills are cached per revision in `.cache/`.

## Maintain the collection

- **Original skills.** Follow the [authoring guide](skills/README.md) to add a skill under `skills/`.
- **Third-party skills.** Review the author's instructions, scripts, and license. Add the HTTPS Git URL, the full commit SHA, and the paths to the skill directories in [skills.lock.json](skills.lock.json). To update a source, review the upstream changes and edit the pinned SHA before rerunning the installer. The initial set comes from [mattpocock/skills](https://github.com/mattpocock/skills).
- **Portability.** Keep personal, reusable material and external source references here. Keep employer-specific code, data, procedures, and credentials in the employer's environment.
