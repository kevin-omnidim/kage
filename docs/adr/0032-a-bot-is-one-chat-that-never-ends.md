# 0032. A bot is one chat that never ends, and only the owner's typed words are a yes

Status: Accepted.

## Decision

- A bot is a folder, `bots/<name>/`, with its character and wake times in `bot.md` and its own memory beside it. Its chat is the private conversation `mac:bot-<name>`, so no Slack post is made. (`src/core/bots.ts`, `src/runtime/bot-files.ts`)
- That conversation keeps one session. It is compacted at `harness.compactTokens` and never rotated. The character goes in the system prompt, so a summary cannot lose it, and it is rendered fresh (`snapshot: false`), so an edit reaches a session that never ends. (`src/core/thread-rotate.ts`, `src/runtime/sdk-sessions.ts`)
- The final text of a turn is the only answer. A bot has no reply tool, so nothing can be answered twice. (`src/runtime/kage-tools.ts`)
- A message to another bot returns at once. The hub keeps it in its store, hands it over when that bot is free, and brings the final text back as its own message. An answer never asks for an answer. (`src/hub/bots.ts`)
- The hub counts hops, never the model. A chain ends after 4 messages, and one chat has at most 8 open. (`src/core/bots.ts`)
- A turn that a crash or a restart cut is reported to the sender and never run again, because it may have acted. A turn that a usage limit stopped is sent again. (`src/hub/bots.ts`)
- A message from a bot, a room or a schedule runs with the owner's tools, and is never the owner's yes for a one-way step. On such a turn Kage's own acting tools are refused. (`askedByOwner` in `src/core/gate.ts`, `askedFirst` in `src/runtime/tools/bot-tools.ts`)
- In a room, code picks who speaks, one at a time: everyone or the bots the owner names, then only a bot that another one named. A room stops after 3 rounds or 10 turns. Each bot has a separate session per room, so a room never fills or blocks its own chat. (`src/core/bot-rooms.ts`)
- A bot speaks first only from a heartbeat, a schedule, an answer or its own background task. `[SILENT]` keeps an empty wake off the screen. (`src/core/bot-screen.ts`)

## How it is checked

`src/core/tests/bots.test.ts`, `src/core/tests/bot-rooms.test.ts` and `src/hub/tests/bots.test.ts`. The session side is in `src/runtime/tests/sdk-sessions.test.ts`.
