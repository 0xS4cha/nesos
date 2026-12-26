# Features

Nesos starts with the essentials: Now Playing, volume and brightness with the
macOS indicators replaced, battery, Bluetooth, calls, timer, downloads and the
shelf, the unlock animation and updates. Everything else is off until you turn
it on, from its page in Settings, where its own options also live. Permissions
are optional: a feature without its permission stays quiet. Settings › Priority
sets which feature wins the notch when several are live.

## The island

- **Peek, then open**: rest the pointer on the notch and one line shows: the track,
  when the timer ends, the next event. Stay a little longer, or click, and it opens.
  Settings › General opens it at once instead, or only on click.
- **At a Glance**: a page of blocks you choose, off until you turn it on in Settings ›
  Pages. The pencil adds, removes, resizes and moves them: player, next event,
  timer, CPU, memory, stay awake and your widgets. A block takes a quarter,
  half or all of the width, on one or two rows; the island is only as tall as the rows
  in use.
- **Companion** (off until you turn it on in Settings › Companion): a little blob that
  shows itself for a few seconds when something happens. The island makes room for it
  beside the notch, on the side you choose, so it covers no window; it can also drip out under the notch, or only
  open its eyes in the edge. It bounces to music, jumps when a timer ends, hops when
  Claude Code or Codex waits for you, cheers after a build and eats the files you drop. It is hungry
  when the battery is low, pants when the Mac is hot and puts its headset on for a call. Its eyes follow
  the pointer, and it yawns, stretches, sneezes or winks as it likes, never the same way twice in a row. In the open
  player it sits on the progress bar, dancing or asleep. Rest the pointer just under the notch to see it, and stroke it.
  It can be black like the notch, keep its name to itself, or take the colour of the
  artwork or of a build; each name has its own shape. It stays hidden while the screen is
  locked, recorded or shared, and in the Presentation profile. Its look is inspired by
  [blobatar](https://github.com/Alain00/blobatar).
- **Pages**: the live activity, then each feature's page. Swipe with two
  fingers or click the dots. The island is only as tall as the page needs, and the pages of
  Claude Code, Codex and GitHub Actions stay away while they have nothing to show.
- **Hide**: the island follows your fingers, and a tick tells when letting go is
  enough. Swipe up with two fingers on the closed island to hide the
  activity; swipe down to bring it back. Swipe up on the open island's top row
  to close it.
- **Second activity**: shown as a small bubble beside the closed island. It comes off
  the island like a drop, and flows back into it.
- **Motion**: the artwork, the timer's digits or a call's icon travel between the
  closed and the open island; good news runs along the edge, a failed build shakes it.
  With Reduce Motion on in macOS, all of this becomes simple fades.
- **Look** (Settings › Appearance): minimal black, glass or classic; the widget
  style follows macOS (default, dark, clear, tinted) or is forced; size of the
  open island; fine-tuning to your notch; which display.
- **Profiles** (Settings › Profiles): each one keeps its own features, priority,
  pages, blocks, look, header and level style. Switch from the menu bar icon, a shortcut,
  or let each turn on by itself: at set hours, with an external display, or with a macOS Focus.
  The display goes first, then the Focus, then the hours, and the profile you had comes back
  afterwards. One you choose yourself stays until the next change. Reading the
  Focus needs Full Disk Access. Size, display and the settings inside each
  feature are shared by all profiles.
- **Shortcuts** (Settings › Shortcuts): none is set at first. "Use Suggested" sets
  ⌃⌥⌘ with N for the island, ← and → for pages, P for the next profile, T for the
  timer, M for the microphone, K to stay awake, C for the colour picker. Once the
  island is open from the keyboard, the arrow keys and Escape work alone.
- **Backup** (Settings › General): Export writes your choices, profiles, shortcuts and the options of
  your widgets to a JSON file; Import puts them back, on this Mac or another, and reopens Nesos. Widgets
  of the gallery are downloaded again; your own scripts are not in the file. Neither are
  secret keys, pinned texts, the shelf, the colour history, the teleprompter's text, nor what depends on the Mac: display, fit to
  the notch, camera, opening at login. What you had before an import is kept in
  `~/Library/Application Support/Nesos/Before the last import.json`. In Settings › Profiles, each
  profile can be exported alone, to share it: it holds its features, pages and look, nothing else.
- **Search in Settings** (⌘F in its window): type "lyrics" or "brightness", and the pages that have
  it are listed with the settings that match. Return opens the first one, a click on a setting opens that one: the page
  scrolls to it, and it blinks.
- **Pages** (Settings › Pages): the order of the pages, and which ones show.
- **Spaces**: the island stays still when you switch desktops and stays above
  full-screen apps. Turn on "Hide over full-screen videos" in Settings › General to
  watch in peace: nothing shows while a video fills the screen, even paused, not even the
  volume and brightness levels or a question from Claude Code or Codex, and shortcuts do
  not open the island. It counts as a video when the app fills the screen and keeps it awake,
  as browsers do for YouTube or Netflix.
- **Lock screen**: the island stays visible while the Mac is locked. It does
  not open there unless you allow it in Settings › General, so pages like the
  clipboard stay out of reach. A glass card above the password shows your call, timer, music, next
  event or pinned widget; when there are several, the others wait beside it as round
  glyphs, and a click brings one forward. Nothing shows when there is nothing to show.
- **Closed island**: as narrow as its content allows, and centred on the notch. Rings show what
  progresses. Names and messages come on a line under the notch, then leave.

## Media

| Feature | What it shows | Settings | Permission |
|---|---|---|---|
| Now Playing | artwork, colours from the artwork, seekable timeline, controls, audio output, synced lyrics | hide delay, artwork colour, lyrics | none |
| Favourites and playlists | star and add-to-playlist buttons for tracks playing in Music | | Automation (Music), asked on first use |

Lyrics come from lrclib.net: the title, artist, album and duration of each
track are sent there. Turn "Show synced lyrics" off to stop it.

## System

| Feature | What it shows | Settings | Permission |
|---|---|---|---|
| Volume, Brightness | the level when it changes; open, a slider to drag, and for the volume mute and the audio output | bar, ring or percentage, in Settings › Appearance | none |
| Replace macOS Indicators | catches the volume and brightness keys so the macOS indicator stays hidden | | Accessibility |
| Battery | charging, fully charged, low battery, and the time left | threshold, full-charge alert | none |
| Bluetooth | devices as they connect, AirPods battery per earbud, Disconnect for headphones and speakers | disconnections | Bluetooth |
| Wi-Fi & VPN | offline, network joined, Personal Hotspot, VPN on or off | VPN | Location, only for network names |
| External Drives | plugged in or ejected, free space, Eject; its page also shows the disk of the Mac | | none |
| Focus | a Focus turning on or off | | Full Disk Access |
| Screen Recording | a red indicator while the screen is recorded or shared, with a button that stops a recording made with ⇧⌘5 | | Accessibility, for that button only |
| Lock Screen | a lock opening when the Mac unlocks; while locked, a card with your call, timer, music, next event and pinned widget | sound, card, what can be on it, title of the event (hidden by default) | none |
| Claude Code | your sessions, and their questions with Allow and Deny. See [its page](claude-code.md) | connect, end alert, keyboard | Automation (Terminal or iTerm2), to select the right tab |
| Codex | the same for Codex. See [its page](codex.md) | connect, end alert, keyboard | Automation (Terminal or iTerm2), to select the right tab |
| Local API | messages and progress sent by your scripts with the [`nesos` command](local-api.md) | install the command | none |
| GitHub Actions | the builds started by your pushes, then whether they passed; a failure opens on the step that failed. A page lists the last ones. Uses the [`gh` command](https://cli.github.com), signed in; hidden from Settings without it. Looks every 30 seconds, every 10 while a build runs | none | none |
| Widgets | pages, blocks and [desktop widgets](widgets.md#on-the-desktop) made by the community, or by your own scripts, from Settings › Widgets, with countdowns and [alerts](widgets.md#alerts). See [their page](widgets.md) | which ones are on, the options of each and its alerts | none |
| System Stats | a page with processor, memory, network and free disk space, with the last minute as a graph | none | none |
| App Volume | a page with the volume of the Mac, then a slider and a mute button for each app playing sound. Apps at 100% are left alone; the others go through a CoreAudio process tap (macOS 14.2 or later) | Reset All | System audio recording, asked on the first change |

## Files

| Feature | What it does | Permission |
|---|---|---|
| Downloads & AirDrop | progress, speed and time left of files arriving in Downloads, then a preview to drag, Open and Show in Finder | none |
| Shelf & AirDrop | drag files onto the notch to keep them, drag them out later, AirDrop them. Point at one to compress it, convert a picture to JPEG, PNG or HEIC, or make it lighter (2560 pixels at most): the new file goes beside the original, which stays as it is. New pictures do not carry the place where the photo was taken | none |
| Screenshots | new screenshots and recordings: copy, show in Finder, AirDrop, delete, drag away | none |
| Clipboard | the last copied texts, images and files; click to copy again, pin to keep. From four items on, a search: click it, type, and Return copies the first result and gives the keyboard back. A copied link, email or postal address offers to open it for a few seconds, a colour shows itself and can be copied as hex, RGB or HSL | none |

The clipboard history stays in memory; only pinned texts are saved. Items
marked concealed or transient by password managers are never recorded.

## Communication and time

| Feature | What it shows | Settings | Permission |
|---|---|---|---|
| Teleprompter | Your text, scrolling right under the camera while you talk. Rest the pointer on it to pause and see its controls. Other alerts wait in the bubble | The text, steady pace or while you speak, words per minute, text size, hidden from shared screens | Microphone, only to follow your voice: its level is read, nothing is recorded |
| Mirror | You, under the camera, before a call. The camera turns off as soon as the island closes | Camera, flipped or not | Camera |
| Calls | duration, microphone and camera in use (a green dot on the closed island), a mute button for every app. The microphone and camera indicator below waits until the call ends | only with a call app | none |
| Microphone & Camera | an orange microphone or green camera whenever one is in use, with the icons of the apps using the microphone, for how long, and a mute button. The microphone comes back on when they are done | none | none |
| Messages | new messages from Messages, WhatsApp, Telegram, Signal, Slack, Discord, Teams. Those of one conversation are grouped, and a page keeps the last ones until you open or remove them, or quit Nesos: in memory only, and out of sight while the Mac is locked | message text, all apps | Full Disk Access |
| Calendar | the next event before it starts, with Join for video calls; a page with the rest of the day, then tomorrow | lead time | Calendars |
| Timer | countdowns set on a ruler (drag it, or hold − and +), adjustable while they run. Several at once, ten at most, each with a name if you give it one: the first to end is in the notch, the next in the bubble, and the page lists them all | sound | none |
| Toolbox | one page with three tools. **Stay awake**: keeps the display on for 15 min, 1 h or until stopped. **Pick a colour**: macOS's magnifier, the colour is copied as hex, RGB or HSL and kept in a history. **Clean**: black screen and keyboard, trackpad and media keys ignored for 30 s to 2 min; hold Esc to stop early | each tool, colour format, cleaning time | Accessibility, for cleaning |
| Updates | looks for a new version at launch and once a day, and shows it in the island with Update, Release Notes, Later and Skip. Update downloads it, checks its signature, installs it and reopens Nesos. The only requests go to GitHub, with no personal data. After an update, a card shows what is new, once; Settings › Updates shows it again | daily check, Check Now | none |
