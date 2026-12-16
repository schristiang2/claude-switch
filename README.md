# Claude Switch 🔄

A menu bar tool for switching between Claude accounts on macOS.

It's mainly a way to open and switch between separate Claude app windows, each signed in to its own account. It also works for Claude Code.

Keep separate profiles, like Work and Personal, and open either one with a single click.

Free and open source. Not affiliated with Anthropic.

## Requirements

- macOS 14 or later
- Claude Desktop and/or Claude Code

## Install

```sh
git clone https://github.com/<your-username>/claude-switch.git
cd claude-switch
scripts/build-app.sh --install
```

This builds the app and copies it to your Applications folder.

If you download a ready-made copy of the app instead, macOS may say it can't verify it, because the app isn't signed with a paid Apple developer account. Go to **System Settings → Privacy & Security** and click **Open Anyway**. You only need to do this once.

## Use

1. Open **Claude Switch**. It looks for Claude profiles already on your Mac and offers to add them.
2. Click 🔄 in the menu bar.
3. Next to a profile, click `>_` for Claude Code or the Claude icon for Claude Desktop.

Click **Open Claude Switch** to add profiles, pick your terminal app, or turn on open at login.

## Command line (optional)

`cswitch` does the same from your terminal:

```sh
ln -s "$PWD/bin/cswitch" ~/.local/bin/cswitch   # install

cswitch list                 # show your profiles
cswitch code personal        # Claude Code as Personal
cswitch desktop work         # Claude Desktop as Work
cswitch new side-project     # make a new profile
cswitch remove side-project  # remove a profile (keeps its folders)
```

## How it works

Each profile is a pair of folders: one for Claude Code and one for Claude Desktop. Each profile signs in on its own and keeps its own settings and history.

- Claude Code runs with `CLAUDE_CONFIG_DIR` set to the profile's folder.
- Claude Desktop opens with `--user-data-dir` set to the profile's folder.

Profiles are saved in `~/.config/claude-switch/profiles.tsv`, shared by the app and `cswitch`.

## License

MIT
