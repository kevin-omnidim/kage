import { execFileSync } from 'node:child_process'
import { copyFileSync, chmodSync, existsSync, mkdirSync, rmSync, statSync } from 'node:fs'
import { join } from 'node:path'
import { MAX_FILE_BYTES } from '../core/slack-files.ts'

export function uploadName(header: string | undefined): string {
  let raw = header ?? ''
  try { raw = decodeURIComponent(raw) } catch { raw = header ?? '' }
  return cleanName(raw)
}

function cleanName(path: string): string {
  const base = path.split(/[\\/]/).at(-1) ?? ''
  const clean = base.replace(/[^\w.-]/g, '_').replace(/^\.+/, '_').slice(-120)
  return clean && clean !== '_' ? clean : 'file'
}

export function uniqueName(dir: string, name: string): string {
  const dot = name.lastIndexOf('.'), stem = dot > 0 ? name.slice(0, dot) : name, ext = dot > 0 ? name.slice(dot) : ''
  let candidate = name
  for (let n = 2; existsSync(join(dir, candidate)); n++) candidate = `${stem}-${n}${ext}`
  return candidate
}

export type Added = { ref: string; name: string }
const UNREAD_PICTURE = /\.(?:heic|heif|tiff?|bmp)$/i

export function addFile(files: string, folder: string, path: string, convert = (from: string, to: string) => { execFileSync('/usr/bin/sips', ['-s', 'format', 'jpeg', from, '--out', to], { stdio: 'ignore', timeout: 20_000 }) }): Added {
  const name = cleanName(path), st = statSync(path, { throwIfNoEntry: false })
  if (!st) throw new Error(`${name} is not there any more`)
  if (!st.isFile()) throw new Error(`${name} is a folder: attach the files in it`)
  if (!st.size) throw new Error(`${name} is empty`)
  if (st.size > MAX_FILE_BYTES) throw new Error(`${name} is over the 25 MB limit`)
  const dir = join(files, folder), picture = UNREAD_PICTURE.test(name)
  mkdirSync(dir, { recursive: true, mode: 0o700 })
  const saved = uniqueName(dir, picture ? name.replace(UNREAD_PICTURE, '.jpg') : name), to = join(dir, saved)
  if (picture) convert(path, to); else copyFileSync(path, to)
  chmodSync(to, 0o600)
  return { ref: `${folder}/${saved}`, name: saved }
}

export function clipboardFile(to: string): boolean {
  rmSync(to, { force: true })
  try { execFileSync('/usr/bin/osascript', ['-e', 'on run a', '-e', 'set d to the clipboard as «class PNGf»', '-e', 'set f to open for access (POSIX file (item 1 of a)) with write permission', '-e', 'write d to f', '-e', 'close access f', '-e', 'end run', to], { stdio: 'ignore', timeout: 20_000 }) } catch { return false }
  return existsSync(to)
}
