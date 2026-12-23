# Bots

A bot is a teammate you talk to in one chat that never ends. It has its own character and memory, wakes by itself, messages other bots, and sits in group chats with them. You talk to it in a terminal, and it goes on working when you close that terminal.

**Read this when** you hear: bot, bot chat, group chat of bots, heartbeat, "why did the bot write to me", "why is the bot silent".

## Use

| You want | Run |
|---|---|
| A new bot | `kage bot add scout Watches the pricing pages of our vendors` |
| To talk to it | `kage bot chat scout` |
| A group chat | `kage bot room launch scout forge`, then `kage bot chat '#launch'` |
| To see them all | `kage bot list` |

In a chat, Enter sends, also while the bot works: it reads the new message in the same turn. `/stop` cuts what it is doing. `yes` or `no` answers an open approval card, which is also in your Slack DM. In a room, `@name` asks one bot, and a line with no name asks all of them.

## The list in Herdr

The hub writes `bots/.bar.json` whenever something changes: each bot and room with its `state` (`idle`, `working`, `waiting` for your yes) and `news` (the first 140 characters of an answer nobody has read). A Herdr mod, `~/.config/herdr-app/mods/bot-bar`, reads that file every second and lists them at the top of the sidebar, one tile each with a face and a name. A click opens the chat over your work with the keyboard in it, and a click anywhere else closes it. The chat is a second mod, `mods/bot-chat`: formatted messages, the step the bot waits for and for how long, Stop, and Yes and No for an approval card. The button beside the cross opens the same chat as a tab in the main window. Under the message box are the model and the thinking effort of the bot. They show what its last answer really ran on, read from the transcript, and a click opens a menu to change them. Enter sends, Shift+Enter starts a new line, and text you did not send is kept for the next time you open it. It runs on `kage bot view`, `find`, `attach`, `say`, `answer` and `cut`, which act as the owner, so a session's shell is refused them. A closed chat has no terminal, so an answer that comes later shows as news.

## The bots at the notch

Kage Notch is a small Mac app, apart from Herdr, so it works over any app and in full screen. Install or update it with `notch/install.sh` (Apple Silicon or Intel, macOS 26 or later, Apple's command line tools). It opens at login; right-click it to change that or to quit.

- **Quiet:** with nothing new you see only the notch. On a screen without one, it hangs from the top edge.
- **A bot has something:** its face and one line show for 8 seconds, then a small face and the number of unread messages stay until you read them, here or in Herdr. It never takes the keyboard by itself.
- **A click** opens the message, marks it read, and the bot says it. The square stops the voice, the speaker says it again.
- **In the open card** you can answer, press Yes or No on an approval, switch to another waiting bot by its face, or open the whole chat in Herdr. A click outside, Escape or the cross closes it. A text you did not send stays until the app quits.
- **Open the app again** (Spotlight, "Kage Notch") to talk to a bot when nothing is waiting.

**Talk to it:** hold Control and Option, speak, and let go. Your words show while you speak, go to Soul at once (or to the bot whose card is open), and the answer is spoken. Three dots mean it is at work; click them to see the chat. The card closes 10 seconds after the voice ends, unless the pointer is on it, a card waits for your yes, or you started to type. Hold the keys again to go on, also while the bot speaks: it stops and listens.

- Pressing another key while you hold them cancels, so shortcuts with Control and Option still work.
- macOS writes the words down on the Mac, in its mixed Indian languages mode (English, Hindi and more in one sentence) where it has one. The sound is not kept and does not leave the Mac. The first time it may download the language.
- The message starts with 🎙, which tells the bot that names and numbers can be misheard: it repeats what it understood before a step that cannot be undone. An approval card still needs a click.
- For 30 minutes after you talked, later messages of that bot are spoken too, such as the result of work it gave to another bot. Not while another app uses the microphone: then they only show, so a call is not disturbed.
- macOS asks once for the microphone, and again after each update, because the app is not signed by a paid developer account.

Apart from that, nothing is spoken without a click.

**The voice** is [Pocket TTS](https://github.com/kyutai-labs/pocket-tts), which runs on the Mac: no message leaves it. The first install downloads about 500 MB of voices from Hugging Face. The program runs only while a bot speaks. It says the first sentences, up to about 360 characters, without tables and code, and money, times, dates and numbers as words, because the model reads `₹4,250` as dollars. Right-click the notch to pick another voice for a bot.

**Change it:** the code is in `notch/`; run `notch/install.sh` after an edit. **Check it:** `"$HOME/Applications/Kage Notch.app/Contents/MacOS/KageNotch" --check` prints `ok`. **Remove it:** turn off "Open at Login" in its menu, quit it, and delete `~/Applications/Kage Notch.app`.

## Its files

Everything is in `~/.config/kage/bots/`. Edit a file and the bot follows it: the wake times within a minute, the character when its session next starts (after about 30 idle minutes).

| File | Holds |
|---|---|
| `<name>/bot.md` | `about` (one line, which the other bots see), `heartbeat` (a cron line in local time; leave it out for a bot that never wakes by itself), `memory: kage` (use Kage's own memory folder, not one of its own), `manager: true` (it may manage the other bots), `model` and `effort` (left out: your own Claude Code default), and below them its character |
| `<name>/chat.jsonl` | Every message of yours and every answer, from the first day, with known secrets masked. The hub adds to it within 20 seconds after each turn. The first time, it reads an old transcript back to its start in small pieces, one every 10 seconds, so a big one takes a few minutes and Kage never stalls. To build a record again from the transcript, move `chat.jsonl` away. Tool output is not in it. `.rooms/<room>.jsonl` is the same for a group chat |
| `<name>/memory/` | What it learned. Only this bot loads it |
| `shared.md` | Facts for every bot, one line each. Each bot reads it when its session starts and may add to it |

To remove a bot, delete its folder, and its chat goes with it. Its heartbeat goes within a minute.

## What it does by itself

- **One session.** At `harness.compactTokens` (200,000) the chat is summed up and goes on. The conversation itself is kept for good in the bot's `chat.jsonl`, and the bot looks up there, with `search_chat`, what the summary dropped.
- **Heartbeat.** It looks at open work and writes to you only when there is news. An empty wake shows nothing. Each wake is a model turn over the whole chat, so three a day is the default. `jobs.dailyUsd` caps all scheduled runs together.
- **Reminders and checks.** Ask for one in the chat. The run comes back to the same chat.
- **News while nobody watches.** The bot's face shows how many unread messages it has, and its eyes blink, until you open its chat. The count survives a restart.

## Between bots

A bot sends with `message_bot` and goes on. The other one works in its own chat and its final text comes back. It does not see the first bot's chat, so the message must hold the goal and what is known. Four messages in a chain is the limit, and a turn that was cut is reported, never repeated.

A message from another bot never counts as your yes. On a turn you did not start, Kage's own tools that post, phone, or change settings and kagelets are refused, and reads still work. A deploy, a delete or a send to a customer waits for you, typing in that bot's own chat, or for a card.

## A bot that manages the others

`manager: true` in a bot's `bot.md` gives it four more tools. Only you can set that line: a manager cannot give it to a bot it makes, or change its own file with these tools.

| Tool | Does |
|---|---|
| `manage_bots` | Lists bots, reads a bot's chat, creates one (12 at most), teaches one a lasting lesson, changes its job, wake times, model or thinking effort, sets who is in a room |
| `sessions` | Lists your coding sessions in Herdr and shows what one says now |
| `stop_bot` | Stops a bot, or retires it: its folder moves to `bots/.retired/` |
| `message_session` | Writes to one of your coding sessions. The message says it is from the bot, not from you |

It uses these on its own wakes too, and `manage_kagelet` and `tell_kagelet` with them. Posting as you, phoning, messaging people and changing settings still wait for your message or a card.

A lesson is a dated line under `## Taught` in the bot's file, and applies when its session next starts. The file before a change is kept as `bot.md.before`. A new bot shows in the list with an unread mark.

## Model and thinking

Pick them in the chat window, tell the bot in words ("use opus max"), or run `kage bot tune scout --model opus --effort high`. `none` goes back to the default. The pick is kept in the bot's file, applies from its next step, and holds in its rooms too. A room shows what each of its bots runs on.

## Pictures and files

In the chat window, drop files anywhere, press Cmd+V for a picture you copied, or click the paperclip. They wait above the message box until you send, and the cross takes one away. Up to 10 files of 25 MB each go with one message, also with no text, and in a room every bot gets them. iPhone photos (HEIC) become JPEG, because the model cannot read HEIC.

A file is copied to `~/.config/kage/files/bot-<name>_/` (`room-<name>_/` for a room) when you attach it, so the original may move. The bot gets its path and opens it. Copies are not deleted by themselves. Herdr draws pictures only from its own folder, so `~/.config/herdr-app/kage-files` is a link to `~/.config/kage/files`: without it the previews are blank. From a terminal: `kage bot attach scout page.png` prints a ref, and `kage bot say scout --file <ref> What is wrong here?` sends it.

## Old messages and search

The chat window opens on the last 80 messages. "Show earlier messages" at the top loads more, back to the first day. The magnifier in the header, or Cmd+F, searches the whole chat: type words, and a click on a result opens the chat at that message. In a terminal: `kage bot find scout pricing page`. A line matches when it holds all of the words, in any order.

The bot searches the same record with `search_chat`, only its own chat, or the room it sits in. If it says that it does not remember, tell it to search.

## Check and undo

`kage bot list` shows each bot and `kage schedule list` shows each heartbeat as `beat-<name>`. `kage thread follow mac:bot-<name>` shows every step. To turn a heartbeat off, remove the `heartbeat` line.

## Kage itself as a bot

A bot with `memory: kage` is Kage in one endless chat: it reads and writes the same memory as Kage in Slack, and you can give it Kage's name. The conversations stay apart. It sees a Slack thread only when it reads it with its Slack tools.

## Limits

Bots use the same `harness.maxSessions` slots as your threads. In a room each bot is one more session. Two bots cannot see each other's chats or memory, only `shared.md` and what they send.

## Decisions

- 2026-12-22: `memory: kage` points at Kage's folder and never copies it, so a lesson lives in one place.
- 2026-12-22: bots show as a list in the sidebar, in place of the spaces list, not in a Herdr space of their own or a bar over the tabs. The owner does not use spaces and wants the bots one click away from any work, the way Grok Bot shows a roster of faces with their state. The hub no longer opens tabs for bots.
- 2026-12-22: the design follows Hermes's bot chats: one session per bot, fire-and-forget messages, 4 hops, rooms with 3 rounds and 10 turns. See [ADR 0032](../adr/0032-a-bot-is-one-chat-that-never-ends.md).
- 2026-12-22: rooms stay short and `(pass)` is allowed, because agents in long debates drop right answers to agree with each other ([Talk Isn't Always Cheap](https://arxiv.org/abs/2509.05396)).
- 2026-12-22: a message must carry its own context, because agents do not ask for what only another one knows ([hidden-profile study](https://arxiv.org/abs/2505.11556)), and passing raw history passes on its drift ([Inherited Goal Drift](https://arxiv.org/abs/2603.03258)).
- 2026-12-22: silence is the default for a wake, because a needless interruption costs trust ([PRISM](https://arxiv.org/abs/2602.01532)).
- 2026-12-22: a cut turn is not repeated, because retries after a crash duplicate what was already done ([Idempotency Is Not Recovery](https://arxiv.org/abs/2611.23353)).
- 2026-12-22: the Herdr chat is a drawn window over `kage bot view`, not `kage bot chat` in a terminal: a terminal shows raw Markdown, cuts words and loses a draft. `kage bot chat` stays for any other terminal.
- 2026-12-22: a manager runs the bots, sessions and kagelets without asking first, because the owner wants one bot that runs the system. What reaches other people or changes Kage's own settings still waits for the owner, since a wake can be started by text that others wrote. Retiring keeps the files.
- 2026-12-22: teaching is a line in the bot's own file, not a message, so it outlives the chat.
- 2026-12-22: the chat shows the model of the last answer, not of the setting, because a setting can name a family (`opus`) and a default can change under it. Two separate small controls in the message box, model and effort, follow Hermes desktop, and the menu rows with one line of help follow Grok and Claude.
- 2026-12-22: each chat has its own record, apart from Claude Code's transcript. The window read the last 1 MB of the transcript, and one screenshot in it hid all older messages; after a sum-up the bot had to look for the owner's words between megabytes of tool output. Search is plain words over that file, with no index: a year of chat is a few megabytes.
- 2026-12-22: an attached file is copied at once, not linked, because a dragged screenshot is a temporary file. The bot gets a path and not the picture itself, the same as a file in Slack, so it opens only what it needs.
- 2026-12-23: the sidebar reads `.bar.json` every second and does not wait for a file-change event. When a build writes thousands of files, macOS delivers those events minutes late, and the faces kept an old unread number and a "working" dot.
- 2026-12-23: the notch is its own app, because Herdr's window is often behind other work and a mod cannot draw outside it.
- 2026-12-23: the voice speaks only on a click or to someone who just talked to it, because messages hold customer details and the Mac may be in a meeting.
- 2026-12-23: Control and Option are the talk keys, because Wispr Flow uses fn, and fn with Control. The app reads the state of the keys 20 times a second, which needs no permission; a real key listener needs access to all typing.
- 2026-12-23: Pocket TTS, not the Mac's voices or Kokoro. macOS gives an app only its basic Indian English voice, which sounds bad. On an M3 Pro, Pocket has a short sentence ready in 0.8 s from a cold start and needs no Python; Kokoro needed 2.1 s for one with its model already loaded.
