# Bots

A bot is a teammate you talk to in one chat that never ends. It has its own character and memory, wakes by itself, messages other bots, and sits in group chats with them. You talk to it in a terminal, and it goes on working when you close that terminal.

**Read this when** you hear: bot, bot chat, group chat of bots, heartbeat, "why did the bot write to me", "why is the bot silent", "the notch is slow", "why did the notch speak up".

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
- **In the open card** you can answer, press Yes or No on an approval, switch to another waiting bot by its face, or open the whole chat in Herdr. A click outside while the bot still speaks folds the card and the voice goes on; Escape or the cross closes it. A text you did not send stays until the app quits.
- **Open the app again** (Spotlight, "Kage Notch") to talk to a bot when nothing is waiting.

**Talk to it:** hold Control and Option, speak, and let go. A soft tick, and your words show for 4 seconds; then a small face with a clock waits with you. They go to Soul (or to the bot whose card is open). Hold the keys again to go on, also while the bot speaks: it stops and listens.

**Talk without holding the keys:** tap Control and Option together twice, quickly. Then just talk: the notch notices about a second after you stop, answers, and listens again.

- It ends when you tap both keys twice again, say goodbye, press nothing and say nothing for 12 seconds, or close the notch. It also ends when another app uses the microphone or an answer needs your yes on a card.
- The microphone is closed while the bot speaks, so it never hears itself. To cut in, hold the two keys and talk; the talk goes on afterwards.
- Words that are plainly for someone else (a video, a person in the room) are dropped: not answered, not kept, not handed over. They still go to Claude to be judged. After three in a row the talk ends. It can misjudge, so hold the keys in a loud room.
- The result of a job is told when you next fall quiet for 12 seconds.

**Two of the same bot answer you.** The quick voice (`notch/talk.ts`) is always free: it has no tools, reads the bot's notes, and starts to answer about 2 seconds after you let go. When the answer is not there 0.3 seconds after your words are written down, it first says one short lead-in, such as "Hmm." or "Okay.", at most once per turn. A yes or no, or fewer than four words, gets none. The working bot has the tools, may be busy, and does the jobs.

| You say | What happens |
|---|---|
| A question that the notes answer | The quick voice answers. The working bot is not disturbed |
| A job, a correction, or a question the notes do not answer | The quick voice says in one sentence what happens now, and your own words go to the working bot. Its answer comes back as below |
| Yes or no to a question the bot asked | Always goes to the working bot, by a fixed rule |
| The quick voice fails or takes over 9 seconds | Your words go to the working bot, as before |

When there was quick talk just before a job, the working bot gets it under your words, so "yes, do that one" is clear. The notch does not show that part. A group chat has no quick voice.

- **Its notes:** `bots/<name>/brief.md` (what the bot keeps up to date for this; it may be a link to another file), the last messages of the chat, the state of the bots, and the coding sessions in Herdr. Without a brief it knows only the rest.
- **The record:** quick talk is in `bots/<name>/talk.jsonl`, apart from the chat. `kage bot find` does not search it.
- **How fast it was:** `bots/.talk-times.jsonl` holds, for each time you talked, the milliseconds from letting go to your words written down (`words`), the first sentence (`thought`), the lead-in if there was one (`lead`) and the first sound of the real answer (`sound`). No words are in it.

**It speaks up by itself.** While you are at the Mac, Soul's notes, chat and sessions are compared once a minute. Only when something changed, and at most every 30 minutes (10 when you come back after 20 minutes away), the model decides whether one thing is worth telling you: something waits only for you, a job finished, something is due today. Mostly it says nothing. If there is something, two soft notes sound and the text shows for 15 seconds with "Tap to hear", then the face waits with a play button for 30 minutes (10 for a meeting). A tap says it aloud; hold the keys to answer it. It stays quiet in calls and while a card is open, and says at most 8 things a day. `bots/<name>/nudges.jsonl` keeps what it said and whether you opened it, and it reads that before the next one. A line `- 2026-12-24 17:30 Sync with Jo` under `## Coming up` in the brief is announced in the 10 minutes before, without a model. The first time you are at the Mac after 05:00 it greets you with `bots/soul/morning.json` when its `day` is today: `say` is shown and spoken on a tap, and `page`, an HTML file on this Mac, opens. It needs no model, so it is there at once and waits for 3 hours. A job of your own writes that file the evening before. To turn all of this off, remove `brief.md`.

**How the answer comes back** depends on how long it took, because after a while you do other work and have forgotten the question:

| When | What happens |
|---|---|
| Within 20 seconds | The card opens and the bot answers at once |
| Later | It waits until you stop typing for 2 seconds (20 seconds at most). Two notes, then the bot opens with the subject: "Hey Ana, I'm back! A few minutes ago you asked me about the big switch." The words show under the notch as they are said; click them for the whole chat |
| You were away for 2 minutes | It waits for you: "Welcome back, Ana. While you were away, I got you an answer about the big switch." |
| Bad news | One low note, an amber name, a level voice, no cheerful opener |
| Urgent | Two low notes, and it does not wait for you to stop typing |
| Another app uses the microphone | Nothing is said, urgent or not. The face waits at the notch, and the bot speaks when the call is over. If a call starts while it speaks, it stops and says it again afterwards. A click on the face still speaks |

It closes 10 seconds after the voice ends, unless the pointer is on it, a card waits for your yes, you started to type, or nobody touched the Mac for 30 seconds: then it stays until you are back. If you talk again before you heard an answer, that answer stays in the next card.

**The line for the ear:** a bot answers a spoken message with a line that starts with 🔊, as `🔊 tone | topic | words`: at most 45 words with the result, the risk and the question. The Mac says that line, and the chat shows only the text under it. The tone is `good`, `plain`, `bad` or `urgent`. `🔊 @forge good | topic | words` is said in the voice and with the face of that bot, so a bot that did the work reports it itself, and several lines make a conversation. Without such a line the first sentences of the answer are said. The rule is in `botPrompt` (`src/core/bots.ts`), the reading of it in `forEar`, the openers and waiting times in `notch/Aloud.swift`.

- Pressing another key while you hold them cancels, so shortcuts with Control and Option still work.
- macOS writes the words down on the Mac, in its mixed Indian languages mode (English, Hindi and more in one sentence) where it has one. The sound is not kept and does not leave the Mac. The first time it may download the language.
- The message starts with 🎙, which tells the bot that names and numbers can be misheard: it repeats what it understood before a step that cannot be undone. An approval card still needs a click.
- For 30 minutes after you talked, later messages of that bot are spoken too, such as the result of work it gave to another bot.
- Names it should know go in `~/.config/kage/bots/words.txt`, one per line. The bots add a name there when it came out wrong.
- macOS asks once for the microphone, and again after each update, because the app is not signed by a paid developer account.

Apart from that, nothing is spoken without a click: what it brings up by itself is shown, not said.

**The voice** is [Chatterbox Turbo](https://huggingface.co/mlx-community/chatterbox-turbo-4bit) (MIT), which can laugh, chuckle and sigh, and runs on the Mac: no message leaves it. For good news it copies a lively recording of the same voice, which the Mac makes once for each voice; for everything else the plain one. It speaks the answers that come later than 20 seconds. It takes about 1.5 GB of memory, needs about 5 seconds to start, and quits 3 minutes after the last word; the notes sound only when it is ready. The speakers are from [kyutai/tts-voices](https://huggingface.co/kyutai/tts-voices) (VCTK, CC BY 4.0, and CC0 donations). It needs Apple Silicon and [uv](https://docs.astral.sh/uv); the installer puts it in `~/Library/Application Support/Kage Notch` and downloads about 1 GB.

**What you see is what opens.** A click opens and reads the message that the notch shows, even when the bot has written newer working notes since; those stand below it in the card. Something that the bot brings up by itself opens alone, without older chat. When a message lands while such an item waits, the message shows first and the item comes back once nothing is unread, until its time runs out. Nothing is swapped while the pointer is on the notch.

**A click plays at once.** The sound of a message is made when it lands, not when you click: Chatterbox makes it, and the notch keeps the last 60 sentences in memory, so the speaker button repeats them at once too. Only looking ahead does not mark a message as read. It takes up to about 15 seconds after the message lands; click sooner and the sentences that are ready play first, or Pocket TTS starts in about half a second. Group chats and approval cards are not made ahead. Each click's time to the first sound is `play`, in milliseconds, in `bots/.talk-times.jsonl`.

The quick voice, and every answer within 20 seconds, is [Pocket TTS](https://github.com/kyutai-labs/pocket-tts): the same speakers, clear but flatter, with the first sound in under 0.3 seconds. The notch cuts the silence that it puts around each sentence. It starts when you press the keys, takes about 0.5 GB, and quits after 3 quiet minutes. It also speaks when Chatterbox is not there, fails, or memory is critically short. Money, times, dates and numbers are said as words, because the models misread them. Right-click the notch to pick another voice for a bot; Arjun, Kabir and Meera have Indian accents.

**Change it:** the code is in `notch/`; run `notch/install.sh` after an edit. **Check it:** `"$HOME/Applications/Kage Notch.app/Contents/MacOS/KageNotch" --check` prints `ok`. To try a whole talk without a microphone, start the app from a terminal with `KAGE_NOTCH_HEAR` (sound files, `tap` to click the notch, or `mic` for six seconds of the real microphone, with `:` between them), `KAGE_NOTCH_SILENT=1`, and `KAGE_DIR` and `KAGE_BIN` set to a test folder and a stand-in for `kage`. **Remove it:** turn off "Open at Login" in its menu, quit it, and delete `~/Applications/Kage Notch.app` and `~/Library/Application Support/Kage Notch`. The models are in the Hugging Face cache, `~/.cache/huggingface/hub` (`mlx-community--chatterbox-turbo-4bit`, `kyutai--tts-voices`, `kyutai--pocket-tts-without-voice-cloning`).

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
- **A restart.** If Kage restarts while a bot works on your message, the bot goes on after the restart and first checks what it already did. A message from another bot is not repeated: the sender hears that the turn was cut.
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

- 2026-12-26: work on the owner's message to a bot now goes on after a restart, because Kage does this for every chat. Messages between bots stay out of it, so nothing is done twice.
- 2026-12-24: a quick voice answers in front of the working bot. Of 18 spoken messages half waited 8 seconds or more for a first word, and "Hello" took 70, because each went through the one busy session. A fast talker with a slower worker behind it is the known answer ([Talker-Reasoner](https://arxiv.org/abs/2410.08328)). It has no tools, so a misheard word can change nothing, and it hands over the owner's own words, not its summary of them.
- 2026-12-24: Sonnet for the quick voice. Haiku was not faster to a first full sentence (1.7 against 1.5 to 2.2 seconds in the middle) and sent a question on that it had just answered.
- 2026-12-24: Pocket TTS for the quick voice and Chatterbox for later answers: 0.2 against 0.7 seconds for a sentence, and 1 against 4.5 seconds from a cold start.
- 2026-12-24: fixed rules decide when to look for something to bring up, and the model only decides whether it is worth it, because asking a model at every event is wasteful ([Do proactive agents need an LLM to decide when to wake?](https://arxiv.org/abs/2605.30152)). It is shown and not spoken, because it can hold customer details.
- 2026-12-24: the owner chose to tap to hear what it brings up. The notch now says so, and it waits 30 minutes instead of 10, because one was missed. A newer one, such as a meeting, replaces it.
- 2026-12-24: with a Bluetooth headset, the Mac's own microphone listens while the lid is open. Switching a headset to its microphone takes about a second, makes its sound worse, and stopped the recorder, so the first press heard nothing while the notch said "Listening". The notch now says that only once sound arrives.
- 2026-12-22: `memory: kage` points at Kage's folder and never copies it, so a lesson lives in one place.
- 2026-12-22: bots show as a list in the sidebar, in place of the spaces list, not in a Herdr space of their own or a bar over the tabs. The owner does not use spaces and wants the bots one click away from any work, the way Grok Bot shows a roster of faces with their state. The hub no longer opens tabs for bots.
- 2026-12-22: the design follows Hermes's bot chats: one session per bot, fire-and-forget messages, 4 hops, rooms with 3 rounds and 10 turns. See [ADR 0037](../adr/0037-a-bot-is-one-chat-that-never-ends.md).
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
- 2026-12-23: a late answer opens with who, when and what you asked, and waits for a pause in your typing. The owner had forgotten the question by the time the answer came. People also wait for a good moment, unless it is urgent ([Edwards et al., 2021](https://arxiv.org/abs/2106.02077)). The rules are fixed and few, because an agent that adapted its interruptions was liked less than one that did not ([2024 study](https://arxiv.org/abs/2405.07528)).
- 2026-12-23: the bot writes what is said apart from what is read, because the first sentences of a long text lost the risk and the question at its end, and only the bot knows how the news feels.
- 2026-12-23: Chatterbox Turbo instead of Pocket TTS, for emotion. Not Kitten TTS 2 (licence limited by revenue) and not the Expresso recordings (not for commercial use).
- 2026-12-23: the notch is its own app, because Herdr's window is often behind other work and a mod cannot draw outside it.
- 2026-12-23: the voice speaks only on a click or to someone who just talked to it, because messages hold customer details and the Mac may be in a meeting.
- 2026-12-23: Control and Option are the talk keys, because Wispr Flow uses fn, and fn with Control. The app reads the state of the keys 20 times a second, which needs no permission; a real key listener needs access to all typing.
- 2026-12-23: Pocket TTS, not the Mac's voices or Kokoro. macOS gives an app only its basic Indian English voice, which sounds bad. On an M3 Pro, Pocket has a short sentence ready in 0.8 s from a cold start and needs no Python; Kokoro needed 2.1 s for one with its model already loaded.
- 2026-12-26: the morning is written the evening before and only shown in the morning, because a laptop with its lid closed sleeps: jobs planned for 07:45 finished minutes after the lid opened.
- 2026-12-29: the notch follows one message from the notification to the card and the voice. It used to open a chat at its newest line, which is often a working note, and an item that the bot brought up opened with the last old chat message, or showed up in another bot's card. An item that the bot brings up now waits up to 15 seconds for its voice before it shows.
- 2026-12-28: the voice of a message is made when it lands. A click used to load the chat, start Chatterbox from nothing and wait for a whole sentence: 3.7 seconds, now 0.08 (medians of 3, muted app, made-up message); a click 2 seconds after landing takes 0.45. What the bot brings up by itself went from about 0.84 to 0.04. The price is that each new message starts Chatterbox (about 1.5 GB for 3 minutes), even one that is never played.
- 2026-12-26: talking without the keys is a double tap and takes turns, with the microphone closed while the bot speaks. Cutting in by voice would need echo removal, and a bot that hears itself answers itself. A double tap, because Control and Option together are easily touched once. The end of a turn is no new word for 0.9 seconds and a quiet microphone; the answer is already being made in that second. The first rehearsal answered a voice in the room, so words for others are now dropped, as Kage's own call does.
- 2026-12-26: a lead-in when the answer is late, and no silence around a sentence. Pocket TTS starts most sentences with 0.2 to 0.55 seconds of silence, which the times counted as sound. With six questions asked twice, the first thing to hear came after 0.92 instead of 2.15 seconds, and the first word of the answer after 1.94 instead of 2.15 (medians). The lead-in is a fixed rule, late only and one per turn, because a repeated filler sounds robotic ([Agora](https://docs.agora.io/en/ai/build/shape-the-conversation/filler-words.md)); `sound` still times the real answer, so the lead-in cannot flatter it. To drop it, set `LATE` in `notch/talk.ts` very high.
- 2026-12-26: the quick voice's rules now name two kinds of turn, talk and job, with six examples. Both models then got 14 of 14 made-up turns right, and it no longer speaks of "the working" bot. Sonnet stays: Haiku started about 0.2 s sooner but once named a wrong weekday. Thinking after a shorter pause (0.1 s instead of 0.25 s) gave no gain, so it was dropped.
