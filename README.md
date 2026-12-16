# Claude Switch

A free, open-source menu bar app for running Claude Code and Claude Desktop
with separate profiles (for example, Work and Personal accounts side by side).

Not affiliated with or endorsed by Anthropic.

> **Status:** early. A small personal tool, shared in case it's useful.

## Menu bar app

- One row per profile, with two buttons:
  - `>_` opens Claude Code for that profile in your terminal
  - the Claude icon opens Claude Desktop on that profile
- **Open Claude Switch** opens a small settings window: profiles, your
  terminal app, and open at login.

Requires macOS 14 or later. Uses Liquid Glass on macOS 26 and later.

```sh
swift run                 # run from source
scripts/build-app.sh      # build dist/Claude Switch.app
```

## Command line: `cswitch`

```sh
cswitch list                    # show profiles
cswitch code <profile> [args]   # Claude Code on that profile
cswitch desktop <profile>       # Claude Desktop on that profile
cswitch new <profile>           # create a profile
cswitch remove <profile>        # remove a profile (keeps its folders)
```

Install: `ln -s "$PWD/bin/cswitch" ~/.local/bin/cswitch`

## How profiles work

Profiles live in `~/.config/claude-switch/profiles.tsv`, one per line:

```
name<TAB>Claude Code config folder<TAB>Claude Desktop data folder
```

- Claude Code runs with `CLAUDE_CONFIG_DIR` set to the profile's folder.
- Claude Desktop is opened with `--user-data-dir` set to the profile's folder.

Each profile signs in separately and keeps its own settings and history.
