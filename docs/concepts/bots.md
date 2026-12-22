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

The hub writes `bots/.bar.json` whenever something changes: each bot and room with its `state` (`idle`, `working`, `waiting` for your yes) and `news` (the first 140 characters of an answer nobody has read). A Herdr mod, `~/.config/herdr-app/mods/bot-bar`, watches that file and lists them at the top of the sidebar, one tile each with a face and a name. A click opens the chat over your work with the keyboard in it, and a click anywhere else closes it. The chat is a second mod, `mods/bot-chat`: formatted messages, what the bot does now, Stop, and Yes and No for an approval card. Enter sends, Shift+Enter starts a new line, and text you did not send is kept for the next time you open it. It runs on `kage bot view`, `say`, `answer` and `cut`, which act as the owner, so a session's shell is refused them. A closed chat has no terminal, so an answer that comes later shows as news.

## Its files

Everything is in `~/.config/kage/bots/`. Edit a file and the bot follows it: the wake times within a minute, the character when its session next starts (after about 30 idle minutes).

| File | Holds |
|---|---|
| `<name>/bot.md` | `about` (one line, which the other bots see), `heartbeat` (a cron line in local time; leave it out for a bot that never wakes by itself), `memory: kage` (use Kage's own memory folder, not one of its own), and below them its character |
| `<name>/memory/` | What it learned. Only this bot loads it |
| `shared.md` | Facts for every bot, one line each. Each bot reads it when its session starts and may add to it |

To remove a bot, delete its folder. Its heartbeat goes within a minute.

## What it does by itself

- **One session.** At `harness.compactTokens` (200,000) the chat is summed up and goes on. The full transcript stays on disk, and the bot is told where, so it can look up what the summary dropped. Claude Code deletes transcripts that nobody touched for 30 days, and then the bot keeps only its memory.
- **Heartbeat.** It looks at open work and writes to you only when there is news. An empty wake shows nothing. Each wake is a model turn over the whole chat, so three a day is the default. `jobs.dailyUsd` caps all scheduled runs together.
- **Reminders and checks.** Ask for one in the chat. The run comes back to the same chat.
- **News while nobody watches.** The bot gets a mark in the list until you open its chat. The mark survives a restart.

## Between bots

A bot sends with `message_bot` and goes on. The other one works in its own chat and its final text comes back. It does not see the first bot's chat, so the message must hold the goal and what is known. Four messages in a chain is the limit, and a turn that was cut is reported, never repeated.

A message from another bot never counts as your yes. On a turn you did not start, Kage's own tools that post, phone, or change settings and kagelets are refused, and reads still work. A deploy, a delete or a send to a customer waits for you, typing in that bot's own chat, or for a card.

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
