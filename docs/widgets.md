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

A link such as `nesos://widget/weather` opens the page of that widget, as the button of
[its web page](https://nesos.sacha-dev.me/widgets/weather/) does. A link never installs
anything: that takes a click on **Install**.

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

## From the terminal

With the [`nesos` command](local-api.md), from Nesos 0.15.0:

```bash
nesos widget new my-widget      # a script that already works, in the folder of Nesos
nesos widget check my-widget    # runs it as Nesos does, and says what is wrong
```

```
✗ my-widget.sh: to fix
  error: rows[1].label: is required
  warning: colour: unknown key, left out. Did you mean color?
```

`check` takes the name of a widget, a script or a folder, then an action and its text if you want to try a
button: `nesos widget check my-widget add "Buy bread"`. That does what the button does, for real. It exits with 0 when there is no error, and 1 otherwise.
The script gets the same `PATH`, time and variables as in Nesos, not those of your shell. The options of a community
widget have their default value; to try another one, set it: `NESOS_OPTION_CITY=Lyon nesos widget check weather`.

To write one for the gallery, `nesos widget new my-widget --in widgets` makes the folder with its `widget.json` and `example.json`.
`check` then reads the examples too.

## Keys

Print one JSON object. Every key is optional.

| Key | Type | Effect |
|---|---|---|
| `title` | text | name of the page, the file's name by default |
| `icon` | text | an SF Symbol name |
| `image` | link | a cover or a photo beside the value, see [Images](#images) |
| `color` | text | white, red, orange, yellow, green, mint, teal, cyan, blue, indigo, purple or pink |
| `value` | text or number | shown large |
| `until` | date | a countdown in place of `value`, see [Countdowns](#countdowns) |
| `since` | date | the time spent since then in place of `value`, see [Time spent](#time-spent) |
| `caption` | text or number | shown under the value |
| `compact` | text or number | what the closed island shows when the widget is there, `value` by default; keep it under 8 characters |
| `text` | text | a paragraph, above the rows |
| `progress` | 0 to 1 | a gauge |
| `chart` | list of numbers | a line, scaled from the lowest to the highest; the last 120 are kept |
| `rows` | list, up to 20 | lines with `label` (required), `value`, `until` or `since`, `icon` or `image`, `color`, `progress`, and `url` or `action` |
| `buttons` | list, up to 3 | `title` (required), with `action`, `url` or both |
| `input` | object | a line to type in, with `action` (required) and `placeholder` |
| `alerts` | list, up to 5 | what is worth a look right now, see [Alerts](#alerts) |
| `refresh` | seconds, 5 to 86400 | time until the next run, 60 by default |
| `background` | true or false | keeps that rhythm when nothing shows the widget, see [When scripts run](#when-scripts-run) |

Links must start with `http://` or `https://`.

## Buttons

A button with an `action` runs the same script again, with the action as first
argument. The script does the work, then prints the page as usual.

```bash
if [ "$1" = "restart" ]; then
    docker restart web >/dev/null
fi
```

A row with an `action` works the same way when clicked.

## Typing

With `input`, the page has a line to type in. Return runs the script with the `action`
as first argument and the text, up to 1000 characters, as second. Always quote it.

```bash
if [ "$1" = "add" ]; then
    printf '%s\n' "$2" >> "$HOME/notes.txt"
fi
echo '{ "input": { "action": "add", "placeholder": "Add a note" } }'
```

The island takes the keyboard only once you click the line, and gives it back with Esc,
a click elsewhere, or when it closes. `compact`, `text`, `input` and the `action` of a row need Nesos 0.10.0;
older versions leave them out.

## Countdowns

`until` is a moment, as Unix time in seconds or as `2027-01-31T18:00:00Z`. Nesos counts down to it by
itself: to the minute, then to the second in the last hour. When it ends, the script runs again.

```bash
echo "{ \"value\": \"25 min\", \"until\": $(($(date +%s) + 1500)), \"caption\": \"left\" }"
```

Keep `value` too: versions before 0.14.0 show it instead. In the closed island, `compact` wins over the countdown.

## Time spent

`since` is the opposite: the time since a moment, written the same way. Nesos counts it by itself, to the second,
then in days and hours after a day. The script does not have to run more often for that.

```bash
echo "{ \"value\": \"5 min\", \"since\": $(($(date +%s) - 300)), \"caption\": \"on this task\" }"
```

Needs Nesos 0.18.0; older versions show `value`, so keep it too. `compact` wins here as well, and `until` when a widget gives both.

## Images

`image` is the address of an image, for the page or for a row, where it takes the place of the icon. Nesos downloads it.

```json
{ "rows": [{ "label": "Stardew Valley", "image": "https://shared.akamai.steamstatic.com/…/capsule_231x87.jpg", "icon": "gamecontroller.fill" }] }
```

- Only `https://`, up to 2 MB, in JPEG, PNG, WebP, GIF (its first image) or HEIC. Ask for a small one when the site can: 320 pixels are enough.
- A widget of the gallery gets images from the sites in its `contacts` only, redirections included. Your own scripts can use any site.
- Nesos sends no cookie, keeps images in memory only, and asks for one again after an hour.
- They show in the island and in the medium and large sizes on the desktop. The previews of the gallery show a grey place instead: nothing is downloaded before you install a widget.

Needs Nesos 0.15.0; older versions show the `icon`.

## Alerts

An alert shows a line under the closed island for a few seconds; a click opens the page of the widget.
Print it for as long as it is true, and an empty list when there is nothing: Nesos remembers what it already showed.

```json
{ "alerts": [{ "id": "down:example.com", "title": "example.com does not answer", "text": "503", "color": "red" }] }
```

| Key | Effect |
|---|---|
| `title` | required |
| `id` | what makes it the same alert from one run to the next, `title` by default; leave out of it what changes, such as a time |
| `text`, `icon`, `color` | more words, and those of the widget by default |

- What is already there on the first run is not announced.
- One that goes away and comes back within an hour stays quiet.
- New ones that come together make one alert. A widget shows one a minute and six an hour at most; the others wait for a later run.
- **Alerts**, on the page of the widget in Settings, turns them off. The switch is there once the script has printed `alerts`.

Needs Nesos 0.14.0; older versions leave them out.

## On the desktop

**On the desktop**, on the page of a widget in Settings, puts it behind your windows, on every
Space. Drag it by any place that is not a button: it sticks to the edges of the screen and of the other widgets.
A right click changes its size, refreshes it, opens its settings or removes it.

| Size | What it shows |
|---|---|
| Small | the value, its caption, the chart and the gauge |
| Medium | the page of the island, with its buttons and its line to type in |
| Large | the same, with the rows under the value |

A script runs once for the island and the desktop. Each widget remembers its display: when that
one is unplugged, it waits on the main one and goes back afterwards. Turning the widget off, or
switching to a profile without widgets, takes it off the desktop until you turn it on again.

## In the closed island

**In the closed island**, on the page of a widget in Settings, keeps its value beside the notch
when nothing else is going on: music, a timer or an alert take its place. One widget at a time.
The island then opens on its page.

The same widget can be on the card of the lock screen, with its title, value, caption and progress, never its rows or its text.
It keeps the last value from before the Mac was locked. To leave it out, turn off **Pinned widget** in Settings › Lock Screen.

## When scripts run

Every `refresh` seconds while the widget can be seen (island open on its page or near it, desktop, closed island, Settings),
or while its alerts are on. Otherwise a widget from the gallery runs every 15 minutes at most, and again as soon as you
open the island if its value is older than `refresh`. One that builds something over time, such as a chart, prints `"background": true` to keep its rhythm.
Your own scripts always keep theirs.

## How scripts run

- In the widgets folder, with `NESOS_WIDGET` set to the file's name, `NESOS_LANGUAGE`
  to the language of the app (`en`, `de`, `es`, `fr`, `it` or `pt`), and a `PATH`
  that includes Homebrew and `~/.local/bin`. The options of a community widget come in `NESOS_OPTION_<id>`. Those of type `secret` are kept in your keychain, not in the preferences. Your shell's own settings are not loaded.
- For 10 seconds and 64 KB of output at most.
- Not while the Mac is locked.
- When a script fails, the page shows the last line it wrote to its error output.

To check one, see [From the terminal](#from-the-terminal).

To show something in the closed island, call the
[`nesos` command](local-api.md) from your script.

## Security

A script does whatever your account can do, like in Terminal: turn on only the
ones you trust. It does not inherit the permissions you gave Nesos, such as
Accessibility or Full Disk Access. If it needs one, macOS asks for the script itself.
