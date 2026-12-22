import { chatView } from '../core/bot-screen.ts'
import { botKey, roomKey } from '../core/bots.ts'
import { addBot, editBot, readBots, retireBot } from '../runtime/bot-files.ts'
import { herdrSessions, readSession, writeSession } from '../runtime/herdr-sessions.ts'
import type { BotAsk, BotManager } from '../runtime/tools/bot-tools.ts'
import { botState, news, openRoom, save, sync, today, tune, type Bots } from './bots.ts'

const MOST_BOTS = 12

function list(b: Bots): string {
  const bots = readBots(b.o.dir).bots.map(x => {
    const key = botKey(x.name), open = b.state.mail.filter(m => m.toKey === key || m.fromKey === key).length, unread = b.state.unread?.[key]
    return `${x.name} (${botState(b, key)}${x.heartbeat ? `, wakes ${x.heartbeat}` : ', no heartbeat'}${x.model ? `, model ${x.model}` : ''}${x.effort ? `, ${x.effort} effort` : ''}${open ? `, ${open} open messages` : ''}${unread ? `, ${unread} unread by the owner` : ''}): ${x.about}`
  })
  return [...bots, ...Object.entries(b.state.rooms).map(([n, r]) => `#${n}: ${r.members.join(', ')}`)].join('\n')
}

function act(b: Bots, self: string, a: BotAsk): string {
  const name = (a.name ?? '').trim().replace(/^[@#]/, '').toLowerCase(), { bots } = readBots(b.o.dir), now = Date.now()
  if (a.action === 'list') return list(b)
  if (a.action === 'room') {
    const r = openRoom(b, name, (a.members ?? []).map(m => m.replace(/^@/, '').toLowerCase()))
    return 'refused' in r ? `refused: ${r.refused}` : `Room ${name}: ${r.members.join(', ')}`
  }
  if (a.action === 'create') {
    if (!a.about?.trim() || !a.character?.trim()) return 'refused: a new bot needs about and character'
    if (bots.length >= MOST_BOTS) return `refused: there are ${MOST_BOTS} bots already. Teach one of them instead, or ask the owner which to retire`
    addBot(b.o.dir, name, a.about, a.character, a.heartbeat ?? 'none')
    sync(b, now)
    news(b, botKey(name), `New bot, made by ${self}: ${a.about}`)
    save(b)
    return `Made ${name}. It is in the owner's list now. Give it its first task with message_bot.`
  }
  if (!bots.some(x => x.name === name)) return `refused: no bot named "${name}". Bots: ${bots.map(x => x.name).join(', ')}`
  if (a.action === 'read') return chatView(b.o.chat(botKey(name)).entries, false).lines.slice(-20).map(l => `[${l.by === 'you' ? 'owner' : l.by === 'bot' ? name : 'woken by'}] ${l.text.slice(0, 1500)}`).join('\n') || 'Nothing in its chat yet.'
  if (name === self) return 'refused: your own character is the owner\'s to change'
  if (a.action === 'teach' ? !a.lesson?.trim() : !a.about && !a.character && !a.heartbeat && !a.model && !a.effort) return `refused: say what to ${a.action}`
  editBot(b.o.dir, name, a.action === 'teach' ? { lesson: a.lesson! } : { ...a.about && { about: a.about }, ...a.character && { character: a.character }, ...a.heartbeat && { heartbeat: a.heartbeat }, ...a.model && { model: a.model }, ...a.effort && { effort: a.effort } }, today())
  if (a.model || a.effort) tune(b, name)
  sync(b, now)
  return `${a.action === 'teach' ? 'Taught' : 'Changed'} ${name}. The file before this is kept beside it as bot.md.before.`
}

function stop(b: Bots, self: string, name: string, retire: boolean): string {
  if (name === self) return 'refused: that is you'
  if (!readBots(b.o.dir).bots.some(x => x.name === name)) return `refused: no bot named "${name}"`
  const said = b.o.stop(botKey(name))
  if (!retire) return said
  for (const [room, r] of Object.entries(b.state.rooms)) if (r.members.includes(name)) {
    b.o.stop(roomKey(name, room))
    r.members = r.members.filter(m => m !== name)
    r.queue = r.queue.filter(m => m !== name)
    if (r.speaking === name) delete r.speaking
    if (r.members.length < 2) delete b.state.rooms[room]
  }
  const kept = retireBot(b.o.dir, name, Date.now())
  delete b.state.news?.[botKey(name)]
  delete b.state.unread?.[botKey(name)]
  sync(b, Date.now())
  save(b)
  return `Retired ${name}. Its files are in ${kept}`
}

const orRefusal = (run: () => string) => { try { return run() } catch (e) { return `refused: ${(e as Error).message}` } }

export const managerOf = (b: Bots, self: string): BotManager => ({
  bots: a => orRefusal(() => act(b, self, a)),
  stop: (name, retire) => orRefusal(() => stop(b, self, name.trim().replace(/^@/, '').toLowerCase(), retire)),
  sessions: id => id ? readSession(id) : herdrSessions(),
  write: (id, text) => writeSession(id, text, self),
})
