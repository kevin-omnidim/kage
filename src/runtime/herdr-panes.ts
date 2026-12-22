import { execFile } from 'node:child_process'
import { existsSync } from 'node:fs'
import { log } from './log.ts'
import { botOf } from '../core/bots.ts'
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

type Herdr = (...args: string[]) => Promise<any>
const herdrCall = (command: string): Herdr => async (...args) => JSON.parse(await new Promise<string>((ok, no) => execFile(command, args, { timeout: 10_000 }, (e, out) => e ? no(e) : ok(out))))
const spaceNamed = async (herdr: Herdr, name: string) => ((await herdr('ls')) as Spaces).spaces.find(s => s.name === name)?.id
async function openTab(herdr: Herdr, spaceName: string, label: string, command: string[]): Promise<{ tab: string }> {
  const s = await spaceNamed(herdr, spaceName), home = process.env.HOME ?? '/', argv = JSON.stringify(command)
  return s ? herdr('do', 'tab.new', '--name', label, '--space', s, '--folder', home, '--argv', argv, '--focus', 'false')
    : herdr('do', 'space.new', '--name', spaceName, '--folder', home, '--tab', label, '--argv', argv, '--focus', 'false')
}
export const botTab = (o: Pick<Options, 'on' | 'herdr' | 'kage'>) => (bot: string) => {
  if (o.on) void openTab(herdrCall(o.herdr), 'Bots', bot, [o.kage, 'bot', 'chat', bot]).catch((e: Error) => log('herdr bot tab failed:', e.message.split('\n')[0]))
}

export function herdrPanes<M>(runner: Runner<M>, o: Options): Runner<M> {
  if (!o.on) return runner
  const tabs = new Map<string, string>()
  let chain: Promise<unknown> = Promise.resolve()
  const later = (f: () => Promise<unknown>) => { chain = chain.then(f).catch((e: Error) => log('herdr pane failed:', e.message.split('\n')[0])) }
  const herdr = herdrCall(o.herdr)
  const space = () => spaceNamed(herdr, o.title)
  const close = (tab?: string) => tab ? herdr('do', 'tab.close', '--id', tab, '--confirmed', 'true').catch(() => undefined) : Promise.resolve()
  later(async () => { const old = await space(); if (old) await herdr('do', 'space.close', '--id', old, '--confirmed', 'true') })
  return {
    ...runner,
    start(key, id, first) {
      runner.start(key, id, first)
      if (botOf(key)) return
      const label = `${o.title} · ${o.placeOf(key)}`
      later(async () => {
        await close(tabs.get(key))
        tabs.set(key, (await openTab(herdr, o.title, label, ['sh', '-c', PANE, 'kage-pane', o.kage, key, label, o.herdr])).tab)
      })
    },
    stop(key) {
      runner.stop(key)
      later(async () => { const t = tabs.get(key); tabs.delete(key); await close(t) })
    },
  }
}
