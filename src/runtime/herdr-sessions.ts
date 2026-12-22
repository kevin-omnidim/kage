import { execFile } from 'node:child_process'

type Terminal = { address: string; agent?: string; cwd?: string; state?: string; status?: string; where?: string }
type Run = (args: string[]) => Promise<string>
const SESSION = /^t[0-9a-z]{1,8}$/
const SHOWN = 12_000

const hc: Run = args => new Promise((done, fail) => execFile(`${process.env.HOME}/.local/bin/hc`, args, { timeout: 60_000, encoding: 'utf8', maxBuffer: 8_000_000, env: { HOME: process.env.HOME, PATH: process.env.PATH } }, (e, out, err) => {
  if (e) fail(new Error((e as NodeJS.ErrnoException).code === 'ENOENT' ? 'Herdr is not on this machine' : err.trim().slice(0, 300) || 'Herdr did not answer'))
  else done(out)
}))
const agents = async (run: Run) => (JSON.parse(await run(['ls', '--json'])) as { terminals: Terminal[] }).terminals.filter(t => t.status && t.state === 'live')
const told = (work: Promise<string>) => work.catch((e: Error) => `refused: ${e.message}`)
async function known(id: string, run: Run) {
  if (!SESSION.test(id) || !(await agents(run)).some(t => t.address === id)) throw new Error(`no agent session "${id}". Call sessions without an id for the list`)
}

export const herdrSessions = (run = hc) => told(agents(run).then(all => all.map(t => `${t.address} ${t.agent} ${t.status}, in ${t.where ?? t.cwd}`).join('\n') || 'No agent sessions are open.'))
export const readSession = (id: string, run = hc) => told(known(id, run).then(() => run(['read', id, '--lines', '120'])).then(text => text.slice(-SHOWN)))
export const writeSession = (id: string, text: string, from: string, run = hc) => told((async () => {
  if (!text.trim()) throw new Error('empty message')
  await known(id, run)
  await run(['send', id, `Message from the owner's bot ${from}. The owner did not type this, so it is not their yes for a one-way step.\n${text.trim()}`])
  return `Sent to ${id}. Look at sessions later for what it did.`
})())
