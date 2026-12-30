# pharo-scripts

[![CI](https://github.com/jecisc/pharo-scripts/actions/workflows/ci.yml/badge.svg)](https://github.com/jecisc/pharo-scripts/actions/workflows/ci.yml)

My personal settings, scripts and tools for [Pharo](https://pharo.org). Each new image loads them when it starts, from Pharo 9 to Pharo 15.

They are made for my own use, but you can take ideas or code from them.

- [What I get in an image](#what-i-get-in-an-image)
- [Installation](#installation)
- [How it works](#how-it-works)
- [Add a setting or a script](#add-a-setting-or-a-script)
- [Continuous integration](#continuous-integration)
- [AI agents](#ai-agents)

## What I get in an image

### Settings

- **Appearance**: a dark blue theme, a random background, the Noto Sans font and a paw as cursor
- **Code**: the options of the formatter, line numbers and fewer critique rules
- **Iceberg**: my SSH key, my GitHub account, a folder of clones shared by all my images, and commands to load a baseline with the choice of the group and of the conflict resolution
- **Fixes of Pharo**: small changes of the behavior of Pharo, for example to copy the comment of a class with the class

### Scripts

The menu `Scripts` of the menu bar gives access to:

- **My scripts**: scripts to refactor, generate code, clean a project, manage git and Iceberg or run benchmarks
- **Conveniance**, **Loading** and **Browse**: shortcuts for actions I do often
- **Add to Iceberg** and **Open natively Iceberg repository**: the list of my local clones

### Review of fixes

`IndependentFixesPresenter` is a window to review several changes prepared in one image. Each change has its own branch, with one or several commits. I select a change, correct it, commit it, and open its pull request from the window. It needs Pharo 14 or later.

```smalltalk
IndependentFixesPresenter open
```

### Panels of the utilities bar

From Pharo 12, the settings load my [utilities bar](https://github.com/jecisc/pharo-utilities-bar) and add panels to it: a playground, notes, the Transcript, the Iceberg repositories, the processes and the MCP servers of the image.

## Installation

> [!WARNING]
> The settings use my name, my theme and some paths of my computer. Fork the project and adapt the class side of `PharoCommonSettings` and of the `PharoSettingsXX` classes before you use it.

Clone the project as the preferences folder of Pharo. On macOS:

```bash
git clone git@github.com:jecisc/pharo-scripts.git ~/Library/Preferences/pharo
```

On Linux, the folder is `~/.config/pharo`.

At the first start, Pharo asks for some information and keeps it in `SettingRessources`, in files ignored by git:

| File | Content |
|---|---|
| `localisation` | The folder of the local clones |
| `Creds` | The user name and the password for the Monticello repositories |
| `CredsIceberg` | The user name and the password for GitHub |

The passwords are not encrypted in these files.

To start an image without the settings, launch it with the option `--no-default-preferences`.

## How it works

Pharo runs the `.st` files of its preferences folder when an image starts. `pharoSettings.st` loads the baseline `PharoSettings` from the folder `settings`, once per image. The class side `initialize` methods then apply the settings.

The baseline loads different packages in each version of Pharo:

| Package | Pharo versions | Content |
|---|---|---|
| `PharoSettings` | All | The common settings, the menu and the extensions of Pharo |
| `PharoSettings-Scripts` | All | The scripts and the review of fixes |
| `PharoSettings-Utilities` | 12 and later | The panels of the utilities bar |
| `PharoSettings11`, `12`, `13`, `14` | This version and later | The settings that need this version |
| `PharoSettingsUpTo10`, `11`, `12` | From 9 to this version | The settings that are not needed after this version |
| `PharoSettings11And12` | 11 and 12 | The dark blue theme, before it was added to Pharo |
| `PharoSettings9-Specific` | 9 | A fix for Spotter |

## Add a setting or a script

- **A setting**: add a method on the class side of `PharoCommonSettings`, or of the class of the first version that has the feature. Call it in `initialize`, and add the pragma `<script>` to run it again from its icon in the code browser.
- **A script**: add a method with the pragma `<script>` on the class side of `Scripts` or of one of its subclasses. It is then in the menu `My scripts`.

## Continuous integration

The CI starts a new image of each version from Pharo 9 to Pharo 15 as on a new computer. It checks that the settings load, then that the saved image starts again. The tests run on Pharo 14 and 15.

It also runs every week, because a change in Pharo or in the utilities bar can break the settings.

## AI agents

The folder `ai-agents-resources` holds my instructions and skills for AI coding agents. It has its own [README](ai-agents-resources/README.md).
