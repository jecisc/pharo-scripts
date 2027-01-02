# AI agents resources

Everything that customises the AI coding agents on this machine: Claude Code and opencode. It lives inside the pharo repo and is tracked by it. Live backlog data is the exception (see `backlog/`).

To set up a new machine, run `./setup.sh` from this folder. It checks prerequisites, creates links, and reports the manual steps.

## Contents

| Path | What it is |
|---|---|
| `AGENTS.md` | Instructions read by both agents at the start of each session. Claude Code reads it through `~/.claude/CLAUDE.md`, and opencode through the `instructions` entry in its config. Holds the Pharo rules, the backlog rules, and the rule to keep `setup.sh` up to date. |
| `setup.sh` | Bootstrap script for a new machine. Safe to re-run. Never overwrites a real file; it warns instead. |
| `skills/` | Your personal skills. Each folder holds one `SKILL.md`. Linked into `~/.claude/skills/` and `~/.config/opencode/skills/`. |
| `skills/make-skill/` | Skill that explains how to create a new personal skill. |
| `scripts/link-skills.sh` | Creates the skill symlinks. Run it after adding a skill. The Pharo MCP skills are linked for opencode only, because Claude Code gets them from the `pharo-agent` plugin. |
| `scripts/ci-failures.py` | Prints the failing tests of a pull request, a branch or a run, from GitHub Actions (smalltalkCI) and the Jenkins of Pharo, and which of them also fail on the target branch. For a job that failed without a failing test, prints the useful lines of its log. Linked as the command `ci-failures`. Use `ci-failures --help` for the arguments. Needs `gh`. |
| `scripts/pharo_image.py` | Makes a Pharo image with a project loaded from your clone, a branch or a pull request, and checks that its code is the same as the files. Linked as the command `pharo-image`. Use `pharo-image --help` for the arguments. Needs `npx` and the `pharo-agent` plugin of Claude Code. |
| `scripts/pharo-test.py` | Runs the tests of a project, a branch or a pull request in new images, one for each version of Pharo that you ask, prints only the failures and deletes the images. With `--compare`, it also tests the commit where the branch started and prints only the new failures. Linked as the command `pharo-test`. Use `pharo-test --help` for the arguments. Needs the same programs as `pharo-image`. |
| `scripts/after-merge.py` | Lists the local branches whose pull request is merged, with their worktrees and stopped images, then deletes them if you agree. The clone goes back to the main branch, updated. Linked as the command `after-merge`. |
| `scripts/weekly-activity.py` | Prints in Markdown the GitHub pull requests, commits pushed without pull request and releases of the previous week, as a base for the weekly report. Use `--date YYYY-MM-DD` for the week of another day. Needs `gh`. |
| `claude/statusline-command.sh` | Status line script (git branch, context, rate limits, model). Symlinked into `~/.claude/`. |
| `claude/task-list/` | Source of the task-list plugin: the Tasks side pane and the `set_tasks` tool. The Claude Code marketplace `cyril-mods` points here. |
| `claude/templates/` | Templates for `~/.claude/settings.json` and `~/.claude/CLAUDE.md`. Placeholders `{{HOME}}` and `{{REPO}}` are filled in by `setup.sh`. |
| `opencode/opencode.template.jsonc` | Template for the opencode config, with the API key replaced by `REPLACE_WITH_YOUR_KEY`. |
| `backlog/` | Two cross-session lists plus their tools. See below. |
| `dashboard/` | One page each for your open pull requests, the approved pull requests of Pharo, the backlogs and the agent monitor. See below. |

## Backlog

The `backlog/` folder holds:
- `agent-findings.md`: problems the agents hit, logged by the agents (`A-` IDs).
- `user-backlog.md`: things you want to work on, updated when you ask (`U-` IDs).
- `archive/`: resolved entries, one file per ISO week.
- `archive-resolved.py`: moves entries marked `done` or `wontfix` into `archive/`.
- `next-id.py`: prints the next free ID and checks for duplicates.
- `README.md`: the entry format and the rules.

The two lists and `archive/` are listed in `backlog/.gitignore`, so git does not track them. The scripts and templates are tracked. A new machine starts with empty lists.

## Dashboard

Open `http://127.0.0.1:8765/` in a browser. The address keeps the selected page (`#backlog`). `dashboard/index.html` also opens from disk, but its Agent monitor page then leads to the served address.

- `index.html` and `dashboard.js`: the rail with the names of the pages. To add a page, add it to the `pages` list of `dashboard.js`.
- `page.js`: what a page is (class `Page`), a page that embeds an address (`EmbeddedPage`) and a page that lists items with filters and a search (`ListPage`).
- `pull-request-pages.js`: the two pages of pull requests. The color of a line is the status of its pull request. `PullRequestsPage` has your open pull requests, grouped by who has to act, with the next step, the checks and the reviews. `ApprovedPullRequestsPage` has the open pull requests of Pharo and its external projects, by anyone, that have a green CI and an approval, also when the reviewer cannot write in the repository. To follow another project, add it to `APPROVED_PROJECTS` in `fetch-pull-requests.py`.
- `backlog-page.js`: the page of the backlogs. `backlog/README.md` says what it does.
- `elements.js`, `live-data.js` and `dashboard.css`: what builds the elements, what reads and sends the data, and the look, for all the pages.
- `fetch-pull-requests.py`: reads the pull requests with `gh`, decides the next step of each of yours (class `PullRequest`), keeps the approved ones of the followed projects (class `ProjectPullRequest`) and writes `pull-requests-data.js`, which git does not track. Run it by hand to refresh the data.
- `agent-monitor-relay.py`: passes `pharo-agent-monitor` (port 4350, to start yourself) on at port 8766. The monitor forbids every page to embed it, and the relay allows only the dashboard.

The launch agent of the backlogs (`com.cyril.backlog-view`) serves the dashboard, runs the relay, reads the pull requests every 5 minutes and answers the "Refresh now" button. It loads `fetch-pull-requests.py` again at each refresh, so only a change of `watch-view.py` or `agent-monitor-relay.py` needs a restart: `launchctl kickstart -k gui/(id -u)/com.cyril.backlog-view` in fish.

## Keeping it current

When you add or change a skill, plugin, marketplace entry, tool dependency, or agent config, update `setup.sh` and the templates in the same change. The rule is in `AGENTS.md`.

Never put secrets in tracked files. Use `REPLACE_WITH_YOUR_KEY` placeholders.
