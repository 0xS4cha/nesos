# Local API

Scripts can show messages and progress in the island, through the `nesos`
command or a Unix socket. For Claude Code, see [its own page](claude-code.md), and [that of Codex](codex.md).

## Set up

1. Turn on Settings › Tools › Local API.
2. Click **Install** there. It links `nesos` into the first of these folders it
   can write to: `/opt/homebrew/bin`, `/usr/local/bin`, `~/.local/bin`. The last
   one may need adding to your `PATH`.
3. Try it: `nesos notify "Hello" --icon hand.wave.fill`

The command itself is in the app, at `Nesos.app/Contents/Helpers/nesos`.

## Commands

| Command | Effect |
|---|---|
| `nesos notify <title>` | a message, for 5 seconds or `--duration` (1 to 60) |
| `nesos show <id> <title>` | an activity that stays until you end it |
| `nesos progress <id> <0-100> [title]` | the same, with a percentage |
| `nesos done <id> [title]`, `nesos fail <id> [title]` | ends it with a success or a failure |
| `nesos dismiss <id>`, `nesos clear` | removes one, or all of them |
| `nesos run [--title <text>] -- <command>` | runs a command, shows it while it works, then whether it succeeded |
| `nesos ask <question> [--body <details>]` | opens the island with Allow and Deny, and waits: exits with 0 when allowed, 1 when denied, 2 without an answer |
| `nesos ping` | checks that Nesos is listening |
| `nesos widget new <name>`, `nesos widget check <name>` | starts a [script widget](widgets.md#from-the-terminal), or says what is wrong with one; Nesos can be closed |

Options: `--icon` (an SF Symbol name), `--color` (white, red, orange, yellow,
green, mint, teal, cyan, blue, indigo, purple, pink), and, except for `run`,
`--body` and `--url` (an http or https link, opened from the island).

`nesos run` exits with the status of its command, and still runs it when Nesos
is closed. The other commands exit with 1 when Nesos doesn't answer: add
`|| true` in scripts that must go on.

## Examples

```bash
nesos run --title "Tests" -- swift test

for i in 1 2 3 4; do
    nesos progress export $((i * 25)) "Exporting" --icon film
    sleep 1
done
nesos done export
```

## The socket

Nesos listens on `~/Library/Application Support/Nesos/nesos.sock`. Send one JSON
object ending with a newline per connection; the answer is `{"ok":true}`, or
`{"ok":false,"error":"…"}`.

```bash
echo '{"command":"notify","title":"Hello"}' | nc -U ~/Library/Application\ Support/Nesos/nesos.sock
```

| Field | Type | Used by |
|---|---|---|
| `command` | `ping`, `notify`, `show`, `progress`, `finish`, `dismiss`, `clear`, `ask` | all |
| `id` | up to 64 characters | `show`, `progress`, `finish`, `dismiss` |
| `title`, `body`, `icon`, `color`, `url` | text | `notify`, `show`, `progress`, `finish`, and `ask` without `url` |
| `value` | 0 to 1 | `progress` |
| `duration` | seconds, 1 to 60 | `notify` |
| `success` | boolean, true by default | `finish` |
| `pid` | process id: the activity goes away when that process ends | `show`, `progress` |

`ask` keeps the connection open until the answer, `{"ok":true,"decision":"allow"}`
or `"deny"`. Without a `decision`, nobody answered. Closing the connection
withdraws the question.

A message is at most 64 KB, and 12 activities can be live at once.

## Security

The socket is readable and writable by your account only, Nesos checks the user
of each connection, and nothing listens on the network. Any program running
under your account can show things in the island, so treat a message there as
you would any notification. The API cannot read your data or
run commands, and no request can answer a question: only a click can. Questions
are never shortened, hidden characters are spelled out, and answers are ignored
for the first moments and while the Mac is locked. Set `NESOS_SOCKET` to use another path, for both the app and the
command.
