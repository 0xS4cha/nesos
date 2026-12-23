# Claude Code

Nesos can show your [Claude Code](https://code.claude.com) sessions in the
island, and answer them from there. It is off by default, and only listed in
Settings on a Mac where Claude Code is installed. Nesos is an independent
project, not made or endorsed by Anthropic.

## Set up

1. Turn on Settings › Tools › Claude Code.
2. Click **Connect…**. Nesos adds its hooks to `~/.claude/settings.json` (or the
   folder in `CLAUDE_CONFIG_DIR`), leaves the rest of the file alone, and keeps a
   copy in `settings.json.nesos-backup`.
3. Start a session. If one was already open, check `/hooks` in it, or restart it.

**Disconnect** removes the hooks. If you move the app, the page offers to update
them. Deleting the app leaves hooks that do nothing.

## What it does

- **Sessions**: a page lists them, those waiting for you first, with how long
  each has been working. Click one to bring back its terminal. In Terminal and
  iTerm2 the right tab is selected, which macOS asks you to allow once.
- **Permissions**: the island opens with the tool and everything it receives,
  changes to files as added and removed lines. **Allow**, **Deny**, or
  **Always…**, which shows the rule Claude Code offers to remember, and where,
  before you confirm it.
- **Keyboard**: ⌃⌥⌘↩ allows and ⌃⌥⌘⌫ denies, only while the question is on
  screen. Can be turned off.
- **Questions with choices**: the options are buttons.
- **Plans**: shown in the island, approved in the terminal.

Every question also stays in the terminal, and the first answer wins. The cross
leaves it to the terminal. So do Nesos being closed, and requests over 20,000
characters.

## Safety

- Answers are ignored for the first 0.7 seconds, so a click already on its way
  does not count, and while the Mac is locked. Nothing shows on the lock screen.
- What you approve is never shortened, and characters that could hide or reorder
  text are spelled out.
- **Always…** only remembers rules that allow something. Suggestions to change
  the permission mode or to open more folders are left to the terminal.
- Prompts and replies never leave Claude Code: the hook passes on the event, the
  folder, the tool and its input, over a socket only your account can use.
- Scripted runs (`claude -p`) are ignored, so they never wait for you.

## How it works

`Contents/Helpers/nesos claude-hook` passes hook events to the app through
`~/Library/Application Support/Nesos/claude.sock`, and prints the answer. The
code is in `Sources/Features/Agents`, shared with [Codex](codex.md), and `Sources/NesosAPI/HookRelay.swift`.
