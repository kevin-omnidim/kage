import { execFile } from 'node:child_process'
import { existsSync } from 'node:fs'
import { log } from './log.ts'
import type { Runner } from '../core/sessions.ts'

const APP_REX = `${process.env.HOME}/Library/Application Support/com.superlogical.rex/RexServer/Versions/Current/Rex Server.app/Contents/MacOS/rex`
export const rexCommand = () => existsSync(APP_REX) ? APP_REX : 'rex'

const PANE = `trap : INT
"$1" thread follow "$2"
printf '\\nPress Enter to take this thread over as Claude Code in a new tab. Kage gets it back when you quit there.\\n'
read _
exec "$4" window new "$3 (you)" -- "$1" thread attach "$2"`

type Options = { on?: boolean; rex: string; kage: string; title: string; placeOf: (key: string) => string }

export function rexPanes<M>(runner: Runner<M>, o: Options): Runner<M> {
  if (!o.on) return runner
  const windows = new Map<string, string>()
  let session: string | undefined
  let chain: Promise<unknown> = Promise.resolve()
  const later = (f: () => Promise<unknown>) => { chain = chain.then(f).catch((e: Error) => log('rex pane failed:', e.message.split('\n')[0])) }
  const rex = (...args: string[]) => new Promise<string>((ok, no) => execFile(o.rex, args, { timeout: 10_000 }, (e, out) => e ? no(e) : ok(out)))
  const find = async () => {
    const all = (JSON.parse(await rex('ls', '--json')) as { sessions: { session_id: string; label: string }[] }).sessions
    return all.find(s => s.session_id === session)?.session_id ?? all.find(s => s.label === o.title)?.session_id
  }
  const close = (w?: string) => w ? rex('window', 'close', w).catch(() => undefined) : Promise.resolve()
  later(async () => { const old = await find(); if (old) await rex('kill', old) })
  return {
    ...runner,
    start(key, id, first) {
      runner.start(key, id, first)
      const label = `${o.title} · ${o.placeOf(key)}`, cmd = ['--', 'sh', '-c', PANE, 'kage-pane', o.kage, key, label, o.rex]
      later(async () => {
        await close(windows.get(key))
        session = await find()
        const made = JSON.parse(session ? await rex('window', 'new', label, '-s', session, '--focus=false', '--json', ...cmd) : await rex('new', o.title, '--window', label, '--json', ...cmd))
        session ??= made.session_id
        windows.set(key, made.window_id ?? made.initial_windows[0].window_id)
      })
    },
    stop(key) {
      runner.stop(key)
      later(async () => { const w = windows.get(key); windows.delete(key); await close(w) })
    },
  }
}
