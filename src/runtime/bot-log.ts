import { appendFileSync, mkdirSync, readFileSync, statSync } from 'node:fs'
import { dirname } from 'node:path'
import type { Ran } from '../core/chat.ts'
import type { Said } from '../core/bots.ts'
import { botsDir } from './bot-files.ts'

export type Mark = { session: string; next: number; ran?: Ran }
export type Kept = { lines: Said[]; mark?: Mark }
export const chatFile = (dir: string, bot: string) => `${botsDir(dir)}/${bot}/chat.jsonl`
export const roomFile = (dir: string, room: string) => `${botsDir(dir)}/.rooms/${room}.jsonl`

const open = new Map<string, Kept & { size: number }>()
export function readKept(file: string): Kept {
  let size = 0
  try { size = statSync(file).size } catch { open.delete(file); return { lines: [] } }
  const was = open.get(file)
  if (was?.size === size) return was
  const kept: Kept & { size: number } = { lines: [], size }
  for (const line of readFileSync(file, 'utf8').split('\n')) {
    if (!line) continue
    try {
      const l = JSON.parse(line) as Said | Mark
      if ('session' in l) kept.mark = l; else kept.lines.push(l)
    } catch {}
  }
  open.set(file, kept)
  return kept
}

export function keepLines(file: string, said: readonly Said[], mark?: Mark) {
  const last = readKept(file).lines.at(-1)?.at ?? 0, fresh = said.filter(l => l.at > last)
  if (!fresh.length && !mark) return
  mkdirSync(dirname(file), { recursive: true, mode: 0o700 })
  appendFileSync(file, [...fresh.map(({ at, by, text, files, say }) => ({ at, by, text, files, say })), ...mark ? [mark] : []].map(x => `\n${JSON.stringify(x)}`).join(''), { mode: 0o600 })
}
