---
name: Changelog
description: How a pull request adds a new version of each plugin that it changes to CHANGELOG.md and plugin.json, and the format
triggers:
  - Before you create or update a pull request
  - Editing CHANGELOG.md, or the version in a plugins/<plugin>/.claude-plugin/, .codex-plugin/, or .cursor-plugin/ plugin.json
globs:
  - "CHANGELOG.md"
  - "plugins/*/.claude-plugin/plugin.json"
  - "plugins/*/.codex-plugin/plugin.json"
  - "plugins/*/.cursor-plugin/plugin.json"
---

## Each plugin has its own version

A user installs the plugins one at a time, so a version says what changed in that one plugin. A pull request adds a new version for each plugin that it changes, and for no other plugin. The version is in these places, and they must be the same:

- The newest section of that plugin in `CHANGELOG.md`, where users see what changed.
- `"version"` in `.claude-plugin/plugin.json`, `.codex-plugin/plugin.json` and `.cursor-plugin/plugin.json` of that plugin. Claude updates an installed plugin only when this value changes. A change to a plugin with no new version reaches nobody.

| The pull request changes | New version |
|---|---|
| A file in `plugins/<plugin>/` | One for that plugin |
| Files in 2 plugins | One for each of the 2 plugins, each with its own section |
| Only `README.md` in `plugins/<plugin>/.claude-plugin/` or `plugins/<plugin>/skills/` | None. These files are notes for the people who work on the plugin. |
| Only files outside `plugins/` (ex. `Docs/`, `.agents/`, `Pipelines/`, `evals/`) | None, and no section in `CHANGELOG.md` |

## Format

```markdown
## [inventor-api 1.1.0] - 2026-12-20

### Added
- A new skill, option, or document. ([PR #16](https://github.com/tylerwarner33/autodesk-agent-skills/pull/16))

### Fixed
- A defect that is corrected. ([PR #16](https://github.com/tylerwarner33/autodesk-agent-skills/pull/16))

## [aps-documentation 1.0.1] - 2026-12-18
```

| Rule | Detail |
|---|---|
| Section heading | `## [<plugin> x.y.z] - yyyy-MM-dd`, one section for each new version of a plugin. The newest section is first. A date is not newer than the date above it, and not in the future. |
| Subsections | Only these, in this order: `Breaking`, `Added`, `Changed`, `Fixed`, `Removed`, `Security`. Leave out a subsection that has no entry. Do not write "None." |
| Entry | One `- ` line for each change. Write what the user sees, not how the code changed. A second line of detail is an indented sub-item. |
| PR link | End each entry with `([PR #<id>](<URL>))`. The PR number is known only after the PR exists: add the link in a second commit, or leave it out. |
| Writing style | ASD-STE100, as in the rest of the repository. Use the skill names without a prefix. |

## Which version

The subsections of the section decide the version. Start from the version of that plugin on `main`:

| Your section has | Bump | Example from 1.2.1 |
|---|---|---|
| A `Breaking` entry | Major | 2.0.0 |
| An `Added` entry, and no `Breaking` | Minor | 1.3.0 |
| Only `Changed`, `Fixed`, `Removed`, or `Security` | Patch | 1.2.2 |

| Subsection | Use for |
|---|---|
| `Breaking` | A user must do something (ex. use a new skill name). Say what to do. |
| `Added` | A new skill, option, or document. |
| `Changed` | A change of behavior in something that exists. |
| `Fixed` | A defect that is corrected. |
| `Removed` | Something that no longer exists. |
| `Security` | A change that closes a risk. |

A new plugin starts at 1.0.0, with an `Added` entry.
A renamed plugin continues the version of its old name, with a `Breaking` entry in a section of the new name.
A removed plugin has a last section with a `Breaking` entry. It has no manifest, so only `CHANGELOG.md` has that version.

The sections with no plugin name (3.1.0 and older) are from the time when all plugins had one version. Each plugin then started again at 1.0.0. Do not change those sections, and do not add one.

## Steps

Do steps 1 to 3 for each plugin that you changed:

1. Find its version on `main`: `"version"` in `plugins/<plugin>/.claude-plugin/plugin.json`.
2. Write your entries in a new section on top of `CHANGELOG.md`. Choose the version from the table above, and use today's date.
3. Set the same version in `"version"` in the 3 manifests (`.claude-plugin/`, `.codex-plugin/`, `.cursor-plugin/`) of that plugin.
4. After you create the pull request, add the PR link to each entry (optional).

When another pull request merges first, merge the latest `main` into your branch, put your sections on top of the other ones, and compute each version again.

The PR validation workflow checks these rules on each pull request (see `.agents/rules/pipelines.md`).

## One changelog

`CHANGELOG.md` at the repository root is the only changelog. Do not add a changelog to a skill folder. Name the skill in the entry instead.
