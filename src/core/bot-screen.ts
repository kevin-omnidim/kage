import type { ChatEntry } from './app-contract.ts'
import { forEar, isSilent, type Aloud, type Said as Kept, type SaidFile } from './bots.ts'

export type Said = { by: 'you' | 'bot' | 'wake' | 'step'; text: string; at: number; files?: SaidFile[]; say?: Aloud[] }
export type ChatView = { lines: Kept[]; doing?: string; since?: number }

export function botScreen() {
  let woke: { text: string; at: number } | undefined, draft: typeof woke
  const typed: string[] = []
  const settle = (): Said[] => {
    const out: Said[] = draft === undefined || isSilent(draft.text) ? [] : [{ by: 'wake', ...woke! }, { by: 'bot', at: draft.at, ...forEar(draft.text) }]
    woke = draft = undefined
    return out
  }
  return {
    settle,
    typed(text: string) { typed.push(text.trim()) },
    show(entries: readonly ChatEntry[]): Said[] {
      const out: Said[] = []
      for (const e of entries) {
        if (e.kind === 'asked') {
          out.push(...settle())
          const at = typed.indexOf(e.text.trim())
          if (at >= 0) typed.splice(at, 1)
          else out.push({ by: 'you', text: e.text, at: e.at, ...e.files?.length && { files: e.files.map(({ name, ref }) => ({ name, ...ref && { ref } })) } })
        } else if (e.kind === 'wake') { out.push(...settle()); woke = { text: e.text.split('\n')[0]!, at: e.at } }
        else if (e.kind === 'note' || e.kind === 'reply') {
          if (woke === undefined) out.push({ by: 'bot', at: e.at, ...forEar(e.text) })
          else draft = { text: e.text, at: e.at }
        } else if (e.kind === 'step' && woke !== undefined) draft = undefined
        else if (e.kind === 'step') out.push({ by: 'step', text: e.title || e.tool, at: e.at })
      }
      return out
    },
  }
}

const VIEW_LINES = 80
export function chatView(entries: readonly ChatEntry[], busy: boolean, most = VIEW_LINES): ChatView {
  const screen = botScreen(), said = [...screen.show(entries), ...busy ? [] : screen.settle()]
  const newest = said.at(-1), done = new Set(entries.flatMap(e => e.kind === 'result' ? [e.of] : [])), from = entries.findLastIndex(e => e.kind === 'asked' || e.kind === 'wake')
  const open = busy ? entries.slice(from + 1).find(e => e.kind === 'step' && !done.has(e.id)) : undefined
  const doing = open?.kind === 'step' ? { doing: open.title || open.tool, since: open.at } : busy && newest?.by === 'step' && { doing: newest.text }
  return { lines: said.filter(s => s.by !== 'step').slice(-most), ...doing }
}
