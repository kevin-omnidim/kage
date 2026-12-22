import { existsSync, mkdirSync, readdirSync, readFileSync, renameSync, writeFileSync } from 'node:fs'
import { BOT_NAME, botFile, parseBot, type Bot } from '../core/bots.ts'

export const botsDir = (dir: string) => `${dir}/bots`
export const sharedFile = (dir: string) => `${botsDir(dir)}/shared.md`
export const readShared = (dir: string) => { try { return readFileSync(sharedFile(dir), 'utf8') } catch { return '' } }

export function readBots(dir: string): { bots: Bot[]; errors: string[] } {
  const bots: Bot[] = [], errors: string[] = []
  let names: string[] = []
  try { names = readdirSync(botsDir(dir)).filter(n => existsSync(`${botsDir(dir)}/${n}/bot.md`)) } catch {}
  for (const name of names.sort()) {
    const b = parseBot(name, readFileSync(`${botsDir(dir)}/${name}/bot.md`, 'utf8'))
    if ('error' in b) errors.push(`${name}: ${b.error}`)
    else bots.push(b)
  }
  return { bots, errors }
}

export function writeBar(dir: string, text: string) {
  const file = `${botsDir(dir)}/.bar.json`
  mkdirSync(botsDir(dir), { recursive: true, mode: 0o700 })
  writeFileSync(`${file}.new`, text, { mode: 0o600 })
  renameSync(`${file}.new`, file)
}

export function addBot(dir: string, name: string, about: string): string {
  if (!BOT_NAME.test(name)) throw new Error(`"${name}" must be a short lowercase name: letters, digits, dashes`)
  const file = `${botsDir(dir)}/${name}/bot.md`
  mkdirSync(`${botsDir(dir)}/${name}/memory`, { recursive: true, mode: 0o700 })
  try { writeFileSync(file, botFile(about), { mode: 0o600, flag: 'wx' }) } catch { throw new Error(`the bot ${name} exists: edit ${file}`) }
  return file
}
