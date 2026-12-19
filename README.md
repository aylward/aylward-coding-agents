# aylward-coding-agents

AI coding-agent setup for the MONAI-Physio workspace
(`C:/src/Projects/MONAI-Physio`). This repository is the workspace's top
folder, where Codex and Claude Code are always started. Agents and skills live
only here; the repositories checked out below it hold none.

## Tracked

| Path | Purpose |
| --- | --- |
| `AGENTS.md` | Workspace instructions loaded by both clients |
| `.agents/skills/` | Skills shared by Codex and Claude Code (one file each) |
| `.agents/settings.json` | Agent permissions for `.agents/` |
| `.claude/agents/` | Claude Code subagents |
| `.codex/agents/` | Codex custom agents |
| `dev-team/` | Development-team ledger (`coordinator.py`), helper, tests, guide, and the policies agents must follow |
| `MONAI-Physio.code-workspace` | Multi-root editor workspace |

## Ignored

Listed in `.gitignore`; each is local to one machine or belongs to another
repository:

- the checkouts: `monai-physio/`, `monai-physio-slicer/`,
  `monai-physio-simpleware/`, `medical-AI-skills/`
  (the `monai-physio-*` product skills), `reference_code/`, `dependencies/`;
- task loops: the `*-loop` skills, their Codex agents, `loop-verifiers/` and
  `loop-worktrees/`;
- project state: `dev-team/evidence/`, `dev-team/state/`, `.claude/data/`;
- `venv/`, `monai-physio-newton/` (a second environment), `network_weights/`,
  `tmp/` and caches.

Add a rule to `.gitignore` when a new local folder appears, so `git status`
shows only agent-setup changes.

## Set up a new machine

1. Clone this repository as the workspace folder, then clone the
   repositories above into it.
2. Create the junction through which Claude Code reads the skills (git cannot
   store it):

   ```powershell
   New-Item -ItemType Junction -Path .claude\skills -Target (Resolve-Path .agents\skills)
   ```

3. Create `venv/` and check the ledger tools:

   ```powershell
   & .\venv\Scripts\python.exe -m unittest discover -s .\dev-team\tests -v
   ```

## Change the setup

Edit on a branch and open a pull request to `main`. Use the commit format in
`dev-team/COMMIT-MESSAGE-FORMAT.txt`. `dev-team/README.md` describes the
ledger and the team's roles.
