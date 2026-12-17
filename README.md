# Claude Switch 🔄

A menu bar tool for switching between Claude accounts on macOS.

Claude Switch provides a visual way to open and switch between separate Claude app windows, each signed in to its own account. It also works with Claude Code in the terminal.

Keep separate profiles, like Work and Personal, and open either one with a single click.

Free and open source. Not affiliated with Anthropic.

<img src="docs/menu.png" width="385" alt="The Claude Switch menu: Work and Personal profiles, each with a terminal button and a Claude button, and an Open Claude Switch button below">

## Requirements

- macOS 14 or later
- Claude Desktop and/or Claude Code

## Install

```sh
git clone https://github.com/schristiang2/claude-switch.git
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

<img src="docs/settings.png" width="460" alt="The Claude Switch settings window: profiles, terminal picker, open at login, feedback and quit">

## How it works

Each profile is a pair of folders: one for Claude Code and one for Claude Desktop. Each profile signs in on its own and keeps its own settings and history.

- Claude Code runs with `CLAUDE_CONFIG_DIR` set to the profile's folder.
- Claude Desktop opens with `--user-data-dir` set to the profile's folder.

Profiles are saved in `~/.config/claude-switch/profiles.tsv`.

Ideas, feature requests and pull requests are welcome. I'd love for this to grow with the open source community. Open an issue to suggest something. 

## License

MIT
