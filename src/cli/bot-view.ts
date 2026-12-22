#!/usr/bin/env node
import { createHash } from 'node:crypto'
import { EFFORTS, MODELS } from '../core/config.ts'
import type { AppCard, ChatEntry } from '../core/app-contract.ts'
import { chatView, type ChatView } from '../core/bot-screen.ts'
import { botKey, botOf, roomKey } from '../core/bots.ts'
import { withoutInvisible } from '../core/gate.ts'
import { askHub, needHub, notRunning } from './home.ts'

const [verb = '', target = '', ...rest] = process.argv.slice(2)
const refuse = (why: string): never => { console.error(why); return process.exit(1) }
if (process.env.KAGE_CLAUDE) refuse('This shell runs inside Kage: a session cannot speak as the owner.')
if (!target) { console.error('Usage: kage bot view|say|answer|cut|tune <name, #room or card> ...'); process.exit(2) }
needHub()

const WAIT_MS = 6000
const ask = async <T>(question: object): Promise<T> => {
  const r = await askHub<T & { refused?: string }>(question).catch((e: Error) => e.message === 'down' ? notRunning() : refuse('Kage did not answer.'))
  return r.refused ? refuse(`${r.refused}.`) : r
}
const name = target.replace(/^[@#]/, ''), room = target.startsWith('#'), key = room ? '' : botKey(name)
const mine = (k: string) => room ? botOf(k)?.room === name : k === key
const clean = (s: string) => withoutInvisible(s).replace(/\x1b/g, '')

type Ran = { model: string; effort?: string }
type Page = { session: string; entries: ChatEntry[]; next: number; ran?: Ran }
type Listed = { bots: { name: string; model?: string; effort?: string }[]; rooms: { name: string; members: string[] }[] }
type Room = { lines: { who: string; text: string; at: number }[]; speaking?: string }
const seen: { session?: string; entries: ChatEntry[]; next?: number; ran?: Ran } = { entries: [] }

async function botNow() {
  const board = await ask<{ live?: { key: string; state: string }[]; waiting?: string[] }>({ type: 'board' })
  const busy = board.live?.some(l => l.key === key && ['busy', 'starting'].includes(l.state)) ?? false
  const page = await ask<Page>({ type: 'chat', key, ...seen.next !== undefined && { after: seen.next } })
  if (page.session !== seen.session) {
    const whole = seen.next === undefined ? page : await ask<Page>({ type: 'chat', key })
    Object.assign(seen, { session: whole.session, entries: whole.entries, next: whole.next, ran: whole.ran })
  } else { seen.entries.push(...page.entries); seen.next = page.next; seen.ran = page.ran ?? seen.ran }
  return { ...chatView(seen.entries, busy), state: busy ? 'working' : board.waiting?.includes(key) ? 'queued' : 'idle' }
}
async function roomNow(): Promise<ChatView & { state: string }> {
  const r = await ask<Room>({ type: 'bot', action: 'read', name })
  return { lines: r.lines.slice(-80).map(l => ({ by: l.who === 'owner' ? 'you' : l.who, text: l.text, at: l.at })), state: r.speaking ? 'working' : 'idle', ...r.speaking && { doing: `${r.speaking} is thinking` } }
}
const roomRan = new Map<string, Ran | undefined>()
async function minds() {
  const { bots, rooms } = await ask<Listed>({ type: 'bot', action: 'list' }), members = room ? rooms.find(r => r.name === name)?.members ?? [] : [name]
  if (room) for (const m of members) if (!roomRan.has(m)) roomRan.set(m, (await ask<Page>({ type: 'chat', key: roomKey(m, name) })).ran)
  return members.map(m => { const { model, effort } = bots.find(b => b.name === m) ?? {}; return { name: m, model, effort, ran: room ? roomRan.get(m) : seen.ran } })
}
async function now() {
  const chat = { ...await (room ? roomNow() : botNow()), minds: await minds() }
  const card = (await ask<{ rows: AppCard[] }>({ type: 'cards' })).rows.find(c => mine(c.key))
  const view = { ...chat, lines: chat.lines.map(l => ({ ...l, text: clean(l.text) })), ...card && { card: { id: card.id, title: clean(card.title), preview: clean(card.preview) } } }
  return { rev: createHash('sha1').update(JSON.stringify(view)).digest('hex').slice(0, 12), ...view }
}

if (verb === 'view') {
  const since = rest[0] === '--since' ? rest[1] : undefined, until = Date.now() + WAIT_MS
  let view = await now()
  while (view.rev === since && Date.now() < until) { await new Promise(r => setTimeout(r, 400)); view = await now() }
  console.log(JSON.stringify(view))
} else if (verb === 'say') {
  await ask({ type: 'bot', action: room ? 'say-room' : 'say', name, text: rest.join(' ') })
} else if (verb === 'answer') {
  if (rest[0] !== 'yes' && rest[0] !== 'no') refuse('Answer yes or no.')
  await ask({ type: 'verdict', id: target, behavior: rest[0] === 'yes' ? 'allow' : 'deny' })
} else if (verb === 'tune' && !room) {
  const flag = (f: string) => { const i = rest.indexOf(f); return i < 0 ? undefined : rest[i + 1] }, model = flag('--model'), effort = flag('--effort')
  if (!model && !effort) refuse(`Give --model (${MODELS.join(', ')}) or --effort (${EFFORTS.join(', ')}), or none for the default.`)
  await ask({ type: 'bot', action: 'tune', name, model, effort })
} else if (verb === 'cut' && !room) {
  console.log((await ask<{ text: string }>({ type: 'end', key, cut: true })).text)
} else refuse('Use view, say, answer, cut or tune.')
