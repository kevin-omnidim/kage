type Line = { n: number; who: string; text: string; at: number; files?: string[] }
export type Room = { members: string[]; log: Line[]; next: number; seen: Record<string, number>; queue: string[]; round: number; turns: number; from: number; speaking?: string }

const ROUNDS = 3
const TURNS = 10
const DELTA = 24
const KEEP = 500
export const OWNER = 'owner'

export const newRoom = (members: string[]): Room => ({ members, log: [], next: 1, seen: {}, queue: [], round: 0, turns: 0, from: 0 })

const called = (text: string, name: string) => new RegExp(`(?<![\\w-])@${name}(?![\\w-])`, 'i').test(text)

function write(r: Room, who: string, text: string, at: number, files?: string[]) {
  r.log.push({ n: r.next++, who, text, at, ...files?.length && { files } })
  r.log = r.log.slice(-KEEP)
}

export function ownerSays(r: Room, text: string, at: number, files?: string[]) {
  write(r, OWNER, text, at, files)
  const named = r.members.filter(m => called(text, m))
  r.from = r.next - 1
  r.round = 1
  r.turns = 0
  r.queue = named.length ? named : [...r.members]
}

function nextRound(r: Room) {
  if (r.queue.length || r.round === 0) return
  const lines = r.log.filter(l => l.who !== OWNER && l.n > r.from)
  r.queue = r.round >= ROUNDS ? [] : r.members.filter(m => lines.some(l => l.who !== m && l.n > (r.seen[m] ?? 0) && called(l.text, m)))
  r.round = r.queue.length ? r.round + 1 : 0
}

export function giveTurn(r: Room): { bot: string; lines: Line[] } | undefined {
  if (r.speaking) return undefined
  if (r.turns >= TURNS) { r.queue = []; r.round = 0 }
  nextRound(r)
  const bot = r.queue.shift()
  if (!bot) return undefined
  const lines = r.log.filter(l => l.n > (r.seen[bot] ?? 0) && l.who !== bot).slice(-DELTA)
  r.seen[bot] = r.next - 1
  r.speaking = bot
  r.turns++
  return { bot, lines }
}

const PASS = /^\W*pass\W*$/i
export function spoke(r: Room, bot: string, text: string, at: number) {
  if (r.speaking !== bot) return
  delete r.speaking
  if (text.trim() && !PASS.test(text.trim())) write(r, bot, text.trim(), at)
}
