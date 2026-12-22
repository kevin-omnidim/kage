import { execFile } from 'node:child_process'
import { existsSync } from 'node:fs'
import { log } from './log.ts'
import type { Runner } from '../core/sessions.ts'

const LOCAL = `${process.env.HOME}/.local/bin/herdr-app`
export const herdrCommand = () => existsSync(LOCAL) ? LOCAL : 'herdr-app'

const PANE = `trap : INT
"$1" thread follow "$2"
printf '\\nPress Enter to take this thread over as Claude Code in a new tab. Kage gets it back when you quit there.\\n'
read _
exec "$4" do tab.new --name "$3 (you)" --argv "[\\"$1\\",\\"thread\\",\\"attach\\",\\"$2\\"]"`

type Options = { on?: boolean; herdr: string; kage: string; title: string; placeOf: (key: string) => string }
type Spaces = { spaces: { id: string; name: string }[] }

export function herdrPanes<M>(runner: Runner<M>, o: Options): Runner<M> {
  if (!o.on) return runner
  const tabs = new Map<string, string>()
  let chain: Promise<unknown> = Promise.resolve()
  const later = (f: () => Promise<unknown>) => { chain = chain.then(f).catch((e: Error) => log('herdr pane failed:', e.message.split('\n')[0])) }
  const herdr = async (...args: string[]) => JSON.parse(await new Promise<string>((ok, no) => execFile(o.herdr, args, { timeout: 10_000 }, (e, out) => e ? no(e) : ok(out))))
  const space = async () => ((await herdr('ls')) as Spaces).spaces.find(s => s.name === o.title)?.id
  const close = (tab?: string) => tab ? herdr('do', 'tab.close', '--id', tab, '--confirmed', 'true').catch(() => undefined) : Promise.resolve()
  later(async () => { const old = await space(); if (old) await herdr('do', 'space.close', '--id', old, '--confirmed', 'true') })
  return {
    ...runner,
    start(key, id, first) {
      runner.start(key, id, first)
      const label = `${o.title} · ${o.placeOf(key)}`, argv = JSON.stringify(['sh', '-c', PANE, 'kage-pane', o.kage, key, label, o.herdr])
      later(async () => {
        await close(tabs.get(key))
        const s = await space(), home = process.env.HOME ?? '/'
        const made = s ? await herdr('do', 'tab.new', '--name', label, '--space', s, '--folder', home, '--argv', argv, '--focus', 'false')
          : await herdr('do', 'space.new', '--name', o.title, '--folder', home, '--tab', label, '--argv', argv, '--focus', 'false')
        tabs.set(key, made.tab)
      })
    },
    stop(key) {
      runner.stop(key)
      later(async () => { const t = tabs.get(key); tabs.delete(key); await close(t) })
    },
  }
}
