# Script widgets

A widget is a script that prints JSON. Nesos runs it from time to time and draws
the result as a page of the open island, and as a block for At a Glance. Any language works.

## Set up

1. Open Settings › Widgets › **Installed**.
2. Click **Add the Example**, then **Open Folder**.
3. Edit `example.sh` and save: the page follows.

Your scripts live in `~/Library/Application Support/Nesos/Widgets`. A new one
must be executable (`chmod +x`) and stays off until you turn it on in Settings.
Up to 8 can be on at once.

## Widgets from the community

Settings › Widgets › **Discover** lists the widgets of [nesos-widgets](https://github.com/0xS4cha/nesos-widgets).
Each has a preview drawn from example data, the commands it needs and the sites
it calls, as declared by its author and read by someone before publication. **See the
Code** shows the script itself.

**Install** checks that the script is the one that was reviewed, then turns it on.
Its options (a city, a currency, dates…) appear under the preview, which follows
your changes; so does a button to add its block to At a Glance. The gear on a
widget's page leads back there, and updates keep your answers.

Updates are never installed on their own: **See What Changes** compares the new
version with your copy first. The list and the code come from GitHub, only when you
open this page. **Remove…** puts the script in the Trash and forgets its options.

To share yours, open a pull request there.

## A first widget

```bash
#!/bin/bash
free=$(df -g / | awk 'NR == 2 { print $4 }')
echo "{ \"title\": \"Disk\", \"icon\": \"internaldrive\", \"value\": \"$free GB\", \"caption\": \"free\" }"
```

## Keys

Print one JSON object. Every key is optional.

| Key | Type | Effect |
|---|---|---|
| `title` | text | name of the page, the file's name by default |
| `icon` | text | an SF Symbol name |
| `color` | text | white, red, orange, yellow, green, mint, teal, cyan, blue, indigo, purple or pink |
| `value` | text or number | shown large |
| `caption` | text or number | shown under the value |
| `progress` | 0 to 1 | a gauge |
| `chart` | list of numbers | a line, scaled from the lowest to the highest; the last 120 are kept |
| `rows` | list, up to 20 | lines with `label` (required), `value`, `icon`, `color`, `progress`, `url` |
| `buttons` | list, up to 3 | `title` (required), with `action`, `url` or both |
| `refresh` | seconds, 5 to 86400 | time until the next run, 60 by default |

Links must start with `http://` or `https://`.

## Buttons

A button with an `action` runs the same script again, with the action as first
argument. The script does the work, then prints the page as usual.

```bash
if [ "$1" = "restart" ]; then
    docker restart web >/dev/null
fi
```

## How scripts run

- In the widgets folder, with `NESOS_WIDGET` set to the file's name, `NESOS_LANGUAGE`
  to the language of the app (`en`, `es` or `fr`), and a `PATH`
  that includes Homebrew and `~/.local/bin`. The options of a community widget come in `NESOS_OPTION_<id>`. Those of type `secret` are kept in your keychain, not in the preferences. Your shell's own settings are not loaded.
- For 10 seconds and 64 KB of output at most.
- Not while the Mac is locked.
- When a script fails, the page shows the last line it wrote to its error output.

To check one, run it in Terminal: `./example.sh | jq`.

To show something in the closed island, call the
[`nesos` command](local-api.md) from your script.

## Security

A script does whatever your account can do, like in Terminal: turn on only the
ones you trust. It does not inherit the permissions you gave Nesos, such as
Accessibility or Full Disk Access. If it needs one, macOS asks for the script itself.
