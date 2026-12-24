# Codex

Nesos can show your [Codex](https://learn.chatgpt.com/docs) sessions in the
island, and answer them from there, as it does for [Claude Code](claude-code.md).
It is off by default, and only listed in Settings on a Mac where Codex was
opened once. Nesos is an independent project, not made or endorsed by OpenAI.

## Set up

1. Turn on Settings › Tools › Codex.
2. Click **Connect…**. Nesos adds its hooks to `~/.codex/hooks.json` (or the
   folder in `CODEX_HOME`), leaves the rest of the file alone, and keeps a copy
   in `hooks.json.nesos-backup`.
3. Open Codex and send a message. It says "Hooks need review", and ignores them
   until you trust them: **Review hooks** shows each one, **Trust all and
   continue** accepts every new hook, not only those of Nesos. `/hooks` brings
   the list back.

**Disconnect** removes the hooks, clears the island and hands outstanding
permissions back to Codex. Reconnect in Settings to accept hooks again.
If you move the app, the page offers to update
them, and Codex asks you to trust them again. If you keep hooks of your own in
`config.toml`, Codex says when it starts that it found two places: both work.

## What it does

- **Sessions**: a page lists them, those waiting for you first, with how long
  each has been working. Sessions in folders with the same name show the last
  six characters of the thread UUID. Click a session to bring back its terminal.
  For sessions from the Codex desktop app, Nesos asks that app to open the thread
  using `codex://threads/<id>`. Support for this link depends on the client.
- **Permissions**: the island opens with the command, the patch or what the tool
  receives, and why Codex asks. **Allow** or **Deny**, also with ⌃⌥⌘↩ and ⌃⌥⌘⌫.

## What differs from Claude Code

- Codex asks in the terminal only once Nesos has given up. While the question is
  in the island, the terminal says "Running hook". The cross hands it over at
  once, and Nesos does it by itself after one minute, while the Mac is locked or
  a full-screen video hides the island, for incomplete requests, and for requests
  over 20,000 characters.
- No **Always…**: Codex does not take rules from a hook. Its own question has it.
- Questions with choices and plans stay in Codex.
- Codex often works in a background server. Nesos then looks for the terminal open on
  the same folder. With two of them on one folder, the button that shows the
  terminal is not there.
- Nesos follows [Codex hooks](https://developers.openai.com/codex/hooks/).
  When a hook includes a turn ID, a late tool result or interrupt from a
  previous turn cannot change the new turn. Older clients without turn IDs
  only provide session-level tracking.
- A client must run the trusted hooks locally. Desktop and Work sessions
  that do not emit them are invisible to Nesos. Hooks do not report every
  error or request for input. If Codex exits without sending a final event
  and its server stays alive, the status can remain stale. Disconnect clears it.

## Safety

The [rules of Claude Code](claude-code.md#safety) apply: answers wait 0.7 seconds, never count
while the Mac is locked, and what you approve is never shortened. Prompts, replies and the results
of tools never leave Codex. `codex exec` is ignored.

## How it works

`Contents/Helpers/nesos codex-hook` passes hook events to the app through
`~/Library/Application Support/Nesos/codex.sock`, and prints the answer. The
code is in `Sources/Features/Agents`, shared with Claude Code, and `Sources/NesosAPI/HookRelay.swift`.
