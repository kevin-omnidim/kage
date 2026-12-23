import { randomUUID } from 'node:crypto'
import type { ChatCursor, ChatEntry } from '../core/app-contract.ts'
import { newRoom, ownerSays, giveTurn, spoke, type Room } from '../core/bot-rooms.ts'
import { BOT_NAME, botKey, filesOf, forEar, botOf, botPlace, botPrompt, HEARTBEAT, isSilent, mailTask, roomKey, roomLines, searchText, sendRefusal, findSaid, type Mail, type Mind } from '../core/bots.ts'
import { chatView } from '../core/bot-screen.ts'
import type { Ran } from '../core/chat.ts'
import { MAX_FILES } from '../core/slack-files.ts'
import type { Conversation, Lane } from '../core/conversations.ts'
import type { Delivery } from '../core/sessions.ts'
import type { Task } from '../core/task.ts'
import { botsDir, editBot, readBots, readShared, sharedFile, wordsFile, writeBar } from '../runtime/bot-files.ts'
import { chatFile, keepLines, readKept, roomFile } from '../runtime/bot-log.ts'
import { log } from '../runtime/log.ts'
import type { Store } from '../runtime/store.ts'
import { managerOf } from './bot-manager.ts'

type State = { mail: Mail[]; rooms: Record<string, Room>; news?: Record<string, string>; unread?: Record<string, number> }
type Options = {
  dir: string; project: string; memory: string
  store: Pick<Store, 'load' | 'save' | 'schedules' | 'addSchedule' | 'removeSchedule' | 'seen' | 'trust' | 'setTrust'>
  ready: (key: string) => 'ready' | 'busy' | 'blocked'
  paused: () => boolean
  cardOpen: (key: string) => boolean
  deliver: (c: Conversation, task: Task, place: string, lane: Lane) => Delivery
  attached: (files: string[]) => string
  say: (key: string, text: string, files?: string[]) => { ok: true } | { refused: string }
  stop: (key: string) => string
  tune: (key: string, pick: Mind) => void
  chat: (key: string, at?: ChatCursor) => Page
}
type Page = { entries: ChatEntry[]; session: string; next: number; from: number; ran?: Ran }
export type Bots = { o: Options; state: State; watched: Map<string, number>; told: Set<string>; bar?: string; grown: Map<string, string>; filling: Map<string, Page>; last: Map<string, { chain: string; hops: number }> }
type Asked = { action?: unknown; model?: unknown; effort?: unknown; name?: unknown; text?: unknown; members?: unknown; after?: unknown; room?: unknown; last?: unknown; find?: unknown; files?: unknown }

const WATCHED = 15_000
const TRIES = 3
const memoryDir = (o: Options, bot: string) => readBots(o.dir).bots.find(x => x.name === bot)?.kageMemory ? o.memory : `${botsDir(o.dir)}/${bot}/memory`
const beatId = (bot: string) => `beat-${bot}`
export const save = (b: Bots) => b.o.store.save('bots', b.state)

export function news(b: Bots, chat: string, text: string) {
  if (Date.now() - (b.watched.get(chat) ?? 0) <= WATCHED) return
  b.state.news = { ...b.state.news, [chat]: forEar(text).text.replace(/\s+/g, ' ').trim().slice(0, 140) }
  b.state.unread = { ...b.state.unread, [chat]: (b.state.unread?.[chat] ?? 0) + 1 }
}
function watch(b: Bots, chat: string) {
  b.watched.set(chat, Date.now())
  if (b.state.news?.[chat] === undefined) return
  delete b.state.news[chat]
  delete b.state.unread?.[chat]
  save(b)
}

function keepRoom(b: Bots, name: string) {
  keepLines(roomFile(b.o.dir, name), (b.state.rooms[name]?.log ?? []).map(l => ({ by: l.who === 'owner' ? 'you' : l.who, at: l.at, ...forEar(l.text), ...filesOf(l.files) })))
}

function firstRead(b: Bots, key: string): Page | undefined {
  const was = b.filling.get(key), page = was ? b.o.chat(key, { session: was.session, before: was.from }) : b.o.chat(key)
  const all = was ? { ...was, from: page.from, entries: [...page.entries, ...was.entries] } : page
  if (all.from > 0 && page.from !== was?.from) { b.filling.set(key, all); return undefined }
  b.filling.delete(key)
  return all
}

function keepChat(b: Bots, bot: string) {
  const key = botKey(bot), file = chatFile(b.o.dir, bot)
  if (b.o.ready(key) === 'busy') return
  const { mark } = readKept(file), more = mark && !b.filling.has(key) ? b.o.chat(key, { after: mark.next }) : undefined
  const page = more && more.session === mark?.session ? more : firstRead(b, key)
  if (!page?.session || (page.session === mark?.session && page.next === mark.next)) return
  const size = `${page.session} ${page.next}`
  if (page === more && b.grown.get(key) !== size) { b.grown.set(key, size); return }
  const ran = page.ran ?? mark?.ran
  keepLines(file, chatView(page.entries, false, Infinity).lines, { session: page.session, next: page.next, ...ran && { ran } })
}

function keep(b: Bots) {
  for (const { name } of readBots(b.o.dir).bots) try { keepChat(b, name) } catch (e) { log(`the chat with ${name} was not kept`, e) }
  for (const name of Object.keys(b.state.rooms)) try { keepRoom(b, name) } catch (e) { log(`the room ${name} was not kept`, e) }
}

export function wholeChat(b: Bots, bot: string) {
  const { lines, mark } = readKept(chatFile(b.o.dir, bot)), last = lines.at(-1)?.at ?? 0
  return [...lines, ...chatView(b.o.chat(botKey(bot), mark && { after: mark.next }).entries, false).lines.filter(l => l.at > last)]
}

const PAGE = 80
const ONLY_FILES = 'Sharing files.'
function history(b: Bots, name: string, m: Asked): object {
  if (!BOT_NAME.test(name)) return { refused: 'a name is a short lowercase word' }
  if (m.room === true) keepRoom(b, name)
  const { lines, mark } = readKept(m.room === true ? roomFile(b.o.dir, name) : chatFile(b.o.dir, name))
  if (typeof m.find === 'string') return { found: findSaid(lines, m.find), total: lines.length }
  return { lines: lines.slice(-(typeof m.last === 'number' && m.last > 0 ? m.last : PAGE)), total: lines.length, ...mark && { mark } }
}

export const botState = (b: Bots, key: string) => b.o.cardOpen(key) ? 'waiting' : b.o.ready(key) === 'busy' ? 'working' : 'idle'

function drawBar(b: Bots) {
  const { cardOpen, dir } = b.o, fresh = b.state.news ?? {}, count = b.state.unread ?? {}
  const state = (key: string) => botState(b, key)
  const bar = JSON.stringify({
    bots: readBots(dir).bots.map(x => ({ name: x.name, about: x.about, state: state(botKey(x.name)), news: fresh[botKey(x.name)], unread: count[botKey(x.name)] })),
    rooms: Object.entries(b.state.rooms).map(([name, r]) => ({ name, members: r.members, state: r.members.some(m => cardOpen(roomKey(m, name))) ? 'waiting' : r.speaking ? 'working' : 'idle', speaking: r.speaking, news: fresh[`#${name}`], unread: count[`#${name}`] })),
  })
  if (bar === b.bar) return
  writeBar(dir, bar)
  b.bar = bar
}

function answer(b: Bots, m: Mail, text: string, now: number) {
  b.state.mail = b.state.mail.filter(x => x.id !== m.id)
  if (m.kind === 'room') { const r = b.state.rooms[m.from]; if (r) { spoke(r, m.to, text, now); if (r.log.at(-1)?.who === m.to && text.trim()) news(b, `#${m.from}`, `${m.to}: ${forEar(text).text}`) } }
  if (m.kind === 'ask') b.state.mail.push({ id: randomUUID(), kind: 'answer', from: m.to, fromKey: m.toKey, to: m.from, toKey: m.fromKey, text, hops: m.hops, chain: m.chain })
}

function fail(b: Bots, m: Mail, why: string, now: number) {
  if (m.kind !== 'answer') return answer(b, m, failed(m, why), now)
  delete m.sent
  m.tries = (m.tries ?? 0) + 1
  if (m.tries < TRIES) return
  b.state.mail = b.state.mail.filter(x => x !== m)
  log(`an answer from ${m.from} never reached ${m.to}: ${why}`)
}

const failed = (m: Mail, why: string) => m.kind === 'room' ? '' : `(${m.to} gave no answer: ${why}. It may have done part of the work, and it does not run again by itself.)`

function askRooms(b: Bots) {
  for (const [name, r] of Object.entries(b.state.rooms)) {
    const turn = giveTurn(r)
    if (turn) b.state.mail.push({ id: randomUUID(), kind: 'room', from: name, fromKey: '', to: turn.bot, toKey: roomKey(turn.bot, name), text: roomLines(turn.lines.map(l => l.files ? { ...l, text: `${l.text}\n${b.o.attached(l.files)}` } : l)), hops: 1, chain: `room-${name}` })
  }
}

function pump(b: Bots, now: number) {
  if (b.o.paused()) return
  for (const m of b.state.mail.filter(x => x.sent && b.o.ready(x.toKey) === 'ready' && !b.o.cardOpen(x.toKey))) fail(b, m, 'its turn was lost', now)
  askRooms(b)
  const names = new Set(readBots(b.o.dir).bots.map(x => x.name)), used = new Set<string>()
  for (const m of [...b.state.mail]) {
    if (m.sent || used.has(m.toKey)) continue
    used.add(m.toKey)
    if (!names.has(m.to)) { if (m.kind === 'answer') b.state.mail = b.state.mail.filter(x => x !== m); else answer(b, m, failed(m, 'that bot is gone'), now); continue }
    if (b.o.ready(m.toKey) !== 'ready') continue
    const { conversation, lane, place } = botPlace(m.toKey)!
    m.sent = true
    save(b)
    if (b.o.deliver(conversation, mailTask(m), place, lane) === 'failed') fail(b, m, 'its session did not start', now)
  }
  save(b)
}

export function sync(b: Bots, now: number) {
  const { store, dir } = b.o, { bots, errors } = readBots(dir)
  for (const e of errors) if (!b.told.has(e)) { b.told.add(e); log('bot file skipped:', e) }
  const jobs = store.schedules().filter(s => s.id.startsWith('beat-') && botOf(s.key)), paused = (store.load('paused-jobs') ?? {}) as object
  for (const s of jobs) if (!bots.some(x => x.heartbeat && beatId(x.name) === s.id)) store.removeSchedule(s.id)
  for (const x of bots) {
    const key = botKey(x.name), id = beatId(x.name), at = botPlace(key)!, was = jobs.find(s => s.id === id)
    if (store.trust(key) === undefined) { store.seen(key, at.conversation, at.place, now); store.setTrust(key, true) }
    if (!x.heartbeat || Object.hasOwn(paused, id) || (was?.cron === x.heartbeat && was.prompt === HEARTBEAT)) continue
    if (was) store.removeSchedule(id)
    store.addSchedule({ id, key, cron: x.heartbeat, prompt: HEARTBEAT, recurring: true, fromOwner: store.trust(key) === true, created: now, lastFired: now, appReply: true })
  }
}

function send(b: Bots, fromKey: string, turn: Task[], to: string, text: string): string {
  const from = botOf(fromKey)!.bot
  const last = turn.length ? undefined : b.last.get(fromKey), origins = last ? [last] : turn.flatMap(t => t.handoff ? [t.handoff] : [])
  const hops = Math.max(0, ...origins.map(h => h.hops)), chain = origins[0]?.chain ?? randomUUID()
  const peers = readBots(b.o.dir).bots.map(x => x.name).filter(n => n !== from)
  const no = sendRefusal({ to, from, text, peers, hops, open: b.state.mail.filter(m => m.kind === 'ask' && m.fromKey === fromKey).length })
  if (no) return no
  b.state.mail.push({ id: randomUUID(), kind: 'ask', from, fromKey, to, toKey: botKey(to), text, hops: hops + 1, chain })
  save(b)
  return `Sent to ${to}. Its answer comes here as a message: do not wait or ask again.`
}

export function openRoom(b: Bots, name: string, members: string[]): { ok: true; members: string[] } | { refused: string } {
  const known = readBots(b.o.dir).bots.map(x => x.name), picked = [...new Set(members)], missing = picked.filter(m => !known.includes(m))
  if (!BOT_NAME.test(name)) return { refused: 'a room name is a short lowercase word' }
  if (missing.length) return { refused: `no bot named ${missing.join(', ')}. Bots: ${known.join(', ') || 'none'}` }
  if (picked.length < 2 || picked.length > 6) return { refused: 'a room takes 2 to 6 bots' }
  const old = b.state.rooms[name]
  if (old?.speaking) return { refused: 'a bot is speaking there: try again when it is done' }
  b.state.rooms[name] = old ? { ...old, members: picked, queue: [], round: 0 } : newRoom(picked)
  save(b)
  return { ok: true, members: picked }
}

export function tune(b: Bots, name: string) {
  const { model, effort } = readBots(b.o.dir).bots.find(x => x.name === name) ?? {}
  for (const key of [botKey(name), ...Object.keys(b.state.rooms).map(r => roomKey(name, r))]) b.o.tune(key, { ...model && { model }, ...effort && { effort } })
}
export const today = () => new Date().toLocaleDateString('en-CA')

function setPick(b: Bots, name: string, m: Asked): object {
  if (!readBots(b.o.dir).bots.some(x => x.name === name)) return { refused: `no bot named "${name}"` }
  const model = typeof m.model === 'string' ? m.model : undefined, effort = typeof m.effort === 'string' ? m.effort : undefined
  try { editBot(b.o.dir, name, { ...model && { model }, ...effort && { effort } }, today()) } catch (e) { return { refused: (e as Error).message } }
  tune(b, name)
  return { ok: true }
}

function command(b: Bots, m: Asked): object {
  const name = typeof m.name === 'string' ? m.name : '', text = typeof m.text === 'string' ? m.text.trim() : ''
  const now = Date.now(), room = Object.hasOwn(b.state.rooms, name) ? b.state.rooms[name] : undefined
  if (m.action === 'list') return { ...readBots(b.o.dir), rooms: Object.entries(b.state.rooms).map(([n, r]) => ({ name: n, members: r.members })) }
  if (m.action === 'tune') return setPick(b, name, m)
  if (m.action === 'history') return history(b, name, m)
  if (m.action === 'room') return openRoom(b, name, Array.isArray(m.members) ? m.members.filter(x => typeof x === 'string') : [])
  if (m.action === 'read' && room) watch(b, `#${name}`)
  if (m.action === 'read') return room ? { lines: room.log.filter(l => l.n > (typeof m.after === 'number' ? m.after : 0)), members: room.members, ...room.speaking && { speaking: room.speaking } } : { refused: `no room named "${name}"` }
  const files = Array.isArray(m.files) ? m.files.filter(x => typeof x === 'string').slice(0, MAX_FILES) : []
  if (!text && !files.length) return { refused: 'empty message' }
  if (m.action === 'say-room') {
    if (!room) return { refused: `no room named "${name}"` }
    ownerSays(room, text || ONLY_FILES, now, files)
    save(b)
    pump(b, now)
    return { ok: true }
  }
  if (m.action !== 'say') return { refused: 'use list, say, room, say-room or read' }
  if (!readBots(b.o.dir).bots.some(x => x.name === name)) return { refused: `no bot named "${name}"` }
  sync(b, now)
  return b.o.say(botKey(name), text || ONLY_FILES, files)
}

export function hubBots(o: Options) {
  const b: Bots = { o, state: { mail: [], rooms: {}, ...o.store.load('bots') as Partial<State> }, watched: new Map(), told: new Set(), grown: new Map(), filling: new Map(), last: new Map() }
  const cut = Date.now()
  for (const m of b.state.mail.filter(x => x.sent && !o.cardOpen(x.toKey))) fail(b, m, 'Kage restarted during its turn', cut)
  return {
    pump: (now: number) => pump(b, now),
    sync: (now: number) => sync(b, now),
    jobs: [{ name: 'bots', every: 60_000, run: (now: number) => sync(b, now) }, { name: 'bot messages', every: 10_000, run: (now: number) => pump(b, now) }, { name: 'bot chats', every: 10_000, run: () => keep(b) }, { name: 'bot bar', every: 1000, run: () => drawBar(b) }],
    command: (m: object) => command(b, m),
    watched: <A, R>(read: (key: string, at?: A) => R) => (key: string, at?: A): R => { if (botOf(key)) watch(b, key); return read(key, at) },
    memoryOf: (key: string) => { const at = botOf(key); return at && memoryDir(o, at.bot) },
    pickOf: (key: string): Mind | undefined => { const at = botOf(key); return at && readBots(o.dir).bots.find(x => x.name === at.bot) },
    picked(key: string, pick: { model?: string; effort?: string }) {
      const at = botOf(key)
      if (at) editBot(o.dir, at.bot, { model: pick.model ?? 'none', effort: pick.effort ?? 'none' }, today())
      return !!at
    },
    promptOf(key: string, session: string): string | undefined {
      const at = botOf(key), { bots } = readBots(o.dir), bot = bots.find(x => x.name === at?.bot)
      return at && bot && botPrompt({ bot, peers: bots.filter(x => x !== bot), memory: memoryDir(o, bot.name), sharedFile: sharedFile(o.dir), wordsFile: wordsFile(o.dir), shared: readShared(o.dir), transcript: `${o.project}/${session}.jsonl`, ...at.room && { room: at.room } })
    },
    toolFor: (key: string, turn: () => Task[]) => { const at = botOf(key); return at && { name: at.bot, send: (to: string, text: string) => send(b, key, turn(), to, text), search: (a: { query?: string; around?: number }) => { if (at.room) keepRoom(b, at.room); return searchText(readKept(at.room ? roomFile(o.dir, at.room) : chatFile(o.dir, at.bot)).lines, a) }, ...readBots(o.dir).bots.find(x => x.name === at.bot)?.manager && { manage: managerOf(b, at.bot) } } },
    answered(key: string, tasks: Task[], text: string) {
      const at = botOf(key), now = Date.now()
      if (!at) return
      const handed = tasks.find(t => t.handoff)?.handoff
      if (handed) b.last.set(key, handed); else if (tasks.length) b.last.delete(key)
      const mail = b.state.mail.filter(m => tasks.some(t => t.handoff?.message === m.id))
      if (text.trim()) for (const m of mail) answer(b, m, text, now)
      if (!mail.some(m => m.kind === 'ask') && !at.room && text.trim() && !isSilent(text)) news(b, key, text)
      save(b)
    },
    settle(tasks: Task[], limited?: true) {
      for (const t of tasks) {
        const m = t.handoff && b.state.mail.find(x => x.id === t.handoff!.message)
        if (!m || o.cardOpen(m.toKey)) continue
        if (limited) delete m.sent
        else fail(b, m, 'its turn ended early', Date.now())
      }
      save(b)
      if (tasks.some(t => t.meta.thread_ts.startsWith('bot-'))) setTimeout(() => pump(b, Date.now()), 500).unref()
    },
  }
}
