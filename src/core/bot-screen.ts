import type { ChatEntry } from './app-contract.ts'
import { isSilent } from './bots.ts'

export type Said = { by: 'you' | 'bot' | 'wake' | 'step'; text: string }

export function botScreen() {
  let woke: string | undefined, draft: string | undefined
  const typed: string[] = []
  const settle = (): Said[] => {
    const out: Said[] = draft === undefined || isSilent(draft) ? [] : [{ by: 'wake', text: woke! }, { by: 'bot', text: draft }]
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
          else out.push({ by: 'you', text: e.text })
        } else if (e.kind === 'wake') { out.push(...settle()); woke = e.text.split('\n')[0]! }
        else if (e.kind === 'note' || e.kind === 'reply') {
          if (woke === undefined) out.push({ by: 'bot', text: e.text })
          else draft = e.text
        } else if (e.kind === 'step' && woke !== undefined) draft = undefined
        else if (e.kind === 'step') out.push({ by: 'step', text: e.title || e.tool })
      }
      return out
    },
  }
}
