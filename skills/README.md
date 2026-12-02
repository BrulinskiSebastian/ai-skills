# Original skills

Create a directory for each skill, such as `skills/review-change/`. Add a `SKILL.md` file with YAML front matter. The `name` must match the directory, and the `description` should explain when Codex should use the skill.

```markdown
---
name: review-change
description: Review a code change for correctness and regressions before it is shared.
---

Review the diff and relevant tests. Report actionable findings with file locations.
```

Keep any supporting references, examples, and scripts in the same skill directory. Run `python3 scripts/install.py` from the repository root to link the new skill, then commit the skill directory to keep it portable. Third-party sources and their pinned revisions are tracked in [skills.lock.json](../skills.lock.json).
