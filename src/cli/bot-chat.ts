#!/usr/bin/env node
import { createInterface } from 'node:readline'
import type { AppCard, ChatEntry } from '../core/app-contract.ts'
import { botScreen, type Said } from '../core/bot-screen.ts'
import { botKey, botOf } from '../core/bots.ts'
import { withoutInvisible } from '../core/gate.ts'
import { askHub, needHub, notRunning } from './home.ts'
import { voice } from './voice.ts'

const arg = (process.argv[2] ?? '').replace(/^@/, '')
if (!arg) { console.error('Usage: kage bot chat <name or #room>'); process.exit(2) }
if (process.env.KAGE_CLAUDE) { console.error('This shell runs inside Kage: a session cannot speak as the owner.'); process.exit(1) }
needHub()
const room = arg.startsWith('#') ? arg.slice(1) : undefined, key = room ? '' : botKey(arg)
type Refused = { refused?: string }
const ask = <T>(question: object) => askHub<T & Refused>(question)
const first = await ask<{ bots: { name: string; about: string }[]; rooms: { name: string; members: string[] }[] }>({ type: 'bot', action: 'list' }).catch((e: Error) => e.message === 'down' ? notRunning() : { refused: e.message, bots: [], rooms: [] })
const about = room ? first.rooms.find(r => r.name === room)?.members.join(', ') : first.bots.find(b => b.name === arg)?.about
if (about === undefined) { console.error(first.refused ? `${first.refused}.` : `There is no ${room ? 'room' : 'bot'} named "${room ?? arg}". kage bot list shows them.`); process.exit(1) }

const rl = createInterface({ input: process.stdin, output: process.stdout, terminal: process.stdin.isTTY })
const clean = (s: string) => withoutInvisible(s).replace(/\x1b/g, '')
let state = '', bell = false, busy = true
const prompt = () => { rl.setPrompt(`${state ? `${voice.dim(state)} ` : ''}${voice.work('›')} `); rl.prompt(true) }
function print(text: string) {
  process.stdout.write('\r\x1b[J')
  console.log(text)
  prompt()
}
const LOOK: Record<Said['by'], (t: string) => string> = {
  you: t => voice.dim(`you  ${t}`), bot: t => `\n${voice.work(room ?? arg)}  ${t}\n`, wake: t => `\n${voice.dim(`◌ ${t.length > 90 ? `${t.slice(0, 90)}…` : t}`)}`, step: t => voice.dim(`  · ${t.split('\n')[0]!.slice(0, 100)}`),
}
const screen = botScreen(), shown = new Set<string>()
const READ_FIRST = 700
let card: AppCard | undefined, cardAt = 0, after: number | undefined, session = '', seen = 0

async function readBot() {
  const r = await ask<{ session: string; entries: ChatEntry[]; next: number }>({ type: 'chat', key, ...after !== undefined && { after } })
  if (r.refused || !r.session) return
  if (r.session !== session && session) { session = r.session; after = undefined; return }
  const said = [...screen.show(r.entries), ...busy ? [] : screen.settle()], backfill = after === undefined
  session = r.session
  after = r.next
  for (const s of backfill ? said.filter(x => x.by !== 'step').slice(-20) : said) print(LOOK[s.by](clean(s.text)))
  if (!backfill && bell && said.some(s => s.by === 'bot')) process.stdout.write('\x07')
}
async function readRoom() {
  const r = await ask<{ lines: { n: number; who: string; text: string }[]; speaking?: string }>({ type: 'bot', action: 'read', name: room, after: seen })
  if (r.refused) return
  for (const l of seen ? r.lines : r.lines.slice(-20)) print(l.who === 'owner' ? LOOK.you(clean(l.text)) : `\n${voice.work(l.who)}  ${clean(l.text)}\n`)
  if (seen && bell && r.lines.some(l => l.who !== 'owner')) process.stdout.write('\x07')
  seen = r.lines.at(-1)?.n ?? seen
  setState(r.speaking ? `${r.speaking} is thinking` : '')
}
const mine = (k: string) => room ? botOf(k)?.room === room : k === key
async function readCards() {
  const open = (await ask<{ rows: AppCard[] }>({ type: 'cards' })).rows.filter(c => mine(c.key))
  if (card && open.some(c => c.id === card!.id)) return
  const c = card = open.find(x => !shown.has(x.id))
  if (c) { shown.add(c.id); cardAt = Date.now(); print(`\n${voice.needsYou(`Approve? ${clean(c.title)}`)}\n${clean(c.preview)}\n${voice.dim('Type yes or no.')}`); if (bell) process.stdout.write('\x07') }
}
async function readState() {
  const live = (await ask<{ live: { key: string; state: string }[]; waiting: string[] }>({ type: 'board' }))
  busy = live.live?.some(l => l.key === key && ['busy', 'starting'].includes(l.state)) ?? false
  setState(live.waiting?.includes(key) ? 'waiting for a free slot' : busy ? 'working' : '')
}
function setState(to: string) { if (to !== state) { state = to; prompt() } }

async function send(text: string) {
  const answer = !card ? undefined : /^y(es)?$/i.test(text) ? 'yes' : /^no?$/i.test(text) ? 'no' : undefined
  if (answer) {
    if (Date.now() - cardAt < READ_FIRST) return print(voice.dim('That card just came up. Read it, then answer again.'))
    const asked = card!
    card = undefined
    const r = await ask<object>({ type: 'verdict', id: asked.id, behavior: answer === 'yes' ? 'allow' : 'deny' })
    return print(voice.dim(r.refused ? `Not answered: ${r.refused}.` : `Said ${answer} to: ${clean(asked.title)}`))
  }
  if (text === '/stop' && !room) { const r = await ask<{ text: string }>({ type: 'end', key, cut: true }); return print(voice.dim(r.text)) }
  if (!room) screen.typed(text)
  const r = await ask<object>({ type: 'bot', action: room ? 'say-room' : 'say', name: room ?? arg, text })
  if (r.refused) print(voice.needsYou(`Not sent: ${r.refused}.`))
}

let lines: string[] = [], flush: NodeJS.Timeout | undefined
rl.on('line', line => {
  lines.push(line)
  clearTimeout(flush)
  flush = setTimeout(() => {
    const text = lines.splice(0).join('\n').trim()
    prompt()
    if (text === '/exit') { rl.close(); return }
    if (text) void send(text).catch(() => print(voice.needsYou('Not sent: Kage did not answer. Send it again in a moment.')))
  }, 40)
})
rl.on('close', () => setTimeout(() => process.exit(0), 200))
console.log(`${voice.work(room ? `#${room}` : arg)}  ${voice.dim(about)}\n${voice.dim(`Enter sends. ${room ? '@name asks one bot. ' : '/stop cuts what it is doing. '}/exit closes this screen; the ${room ? 'bots keep' : 'bot keeps'} working.`)}`)
prompt()
let down = false
while (true) {
  try {
    if (room) await readRoom(); else { await readState(); await readBot() }
    await readCards()
    bell = true
    if (down) { down = false; setState('') }
  } catch { if (!down) { down = true; setState('Kage is restarting') } }
  await new Promise(r => setTimeout(r, 1000))
}
