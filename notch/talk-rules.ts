export type Line = { at: number; by: string; text: string; opened?: boolean }
export type Session = { id: string; name: string; state: string }

export const norm = (s: string) => s.toLowerCase().replace(/[^\p{L}\p{M}\p{N}' ]+/gu, ' ').replace(/\s+/g, ' ').trim()

const VERDICT = /^(yes|yeah|yep|yup|no|nope|nah|ok|okay|sure|haan|nahi|theek hai|do it|go ahead|go for it|send it|please do|don't|do not|leave it|not now|stop|cancel)\b/
export const isVerdict = (said: string, before: string) => before.includes('?') && VERDICT.test(norm(said))

const QUESTION = /\?|^(what|whats|what's|who|who's|when|where|which|why|how|is|are|am|was|were|do|does|did|has|have|had|can|could|will|would|should|any|tell me)\b/i
const LATE = { question: ['Hmm.', "Let's see.", 'Well.'], other: ['Okay.', 'Right.'] }
export function leadIn(said: string, before: string, n: number): string | undefined {
  if (norm(said).split(' ').length < 4 || isVerdict(said, before)) return
  const from = QUESTION.test(said.trim()) ? LATE.question : LATE.other
  return from[n % from.length]
}

const MARK = /\[(WORK|SKIP|LEARN)[^\]]*\]?/g
export function speech(all: string, last: boolean): { sentences: string[]; work: boolean } {
  const cut = all.search(/\[(?!laugh|chuckle|sigh)/), open = (cut < 0 ? all : all.slice(0, cut)).replace(/[*_`#]+/g, '')
  const whole = last || cut >= 0, sentences: string[] = []
  let at = 0
  for (const m of open.matchAll(/[\s\S]*?[.!?।]["']?(?=\s)(?<!\b(?:mr|ms|dr|vs|e\.g|i\.e)\.)/gi)) { sentences.push(m[0].trim()); at = m.index + m[0].length }
  if (whole && open.slice(at).trim()) sentences.push(open.slice(at).trim())
  return { sentences: sentences.filter(Boolean), work: [...all.matchAll(MARK)].some(m => m[1] === 'WORK') }
}

export function handOver(said: string, quick: readonly Line[], owner = 'Owner'): string {
  if (!quick.length) return said
  const lines = quick.slice(-8).map(l => `> ${l.by === 'you' ? owner : 'Your quick voice'}: ${l.text.replace(/\s+/g, ' ')}`)
  return `${said}\n\nJust before this, answered by your quick voice from your notes:\n${lines.join('\n')}`
}

export function comingUp(brief: string, day: string, now: Date): { key: string; text: string } | undefined {
  const part = /^## Coming up\n([\s\S]*?)(?=^## |(?![\s\S]))/m.exec(brief)?.[1] ?? ''
  for (const m of part.matchAll(/^- (\d{4}-\d\d-\d\d) (\d\d):(\d\d) (.+)$/gm)) {
    if (m[1] !== day) continue
    const left = Number(m[2]) * 60 + Number(m[3]) - now.getHours() * 60 - now.getMinutes()
    if (left >= 1 && left <= 10) return { key: `${m[1]} ${m[2]}:${m[3]} ${m[4]}`, text: `In ${left} minute${left === 1 ? '' : 's'}: ${m[4]!.trim()}` }
  }
}

export function goodMorning(raw: string, day: string, hour: number, told: readonly Line[]): { text: string; page?: string } | undefined {
  let m: { day?: unknown; say?: unknown; page?: unknown }
  try { m = JSON.parse(raw) } catch { return }
  if (m.day !== day || typeof m.say !== 'string' || !m.say || hour < 5 || told.some(t => t.text === m.say)) return
  return { text: m.say, ...typeof m.page === 'string' && /^\/.+\.html$/.test(m.page) && { page: m.page } }
}

export const MOST_A_DAY = 8
const GAP = 30 * 60_000, GAP_BACK = 10 * 60_000
export function mayLook(o: { now: number; back: boolean; looked: number; today: number; same: boolean }): boolean {
  return !o.same && o.today < MOST_A_DAY && o.now - o.looked >= (o.back ? GAP_BACK : GAP)
}

export const seenAs = (sessions: readonly Session[]) => sessions.map(s => `${s.id} ${s.state}`).sort().join('\n')
