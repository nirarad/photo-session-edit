# For AI agents

This repository is one skill for editing photo sessions. It works with any AI agent that can run Windows PowerShell commands and look at images.

When the user wants photos edited, read [SKILL.md](SKILL.md) completely and follow its flow. Open files in `references/` only when the flow points to them. `<skill>` in the commands is the folder of this file.

You do not need a special question form, subagents or a particular model. SKILL.md and `references/review.md` describe what to do without them.

When changing this repository: run `tests\run-tests.ps1`, keep scripts working in Windows PowerShell 5.1, and never add photos, personal names, local paths or settings from a real session.
