import { test } from 'node:test'
import assert from 'node:assert/strict'
import { mkdirSync, mkdtempSync, readFileSync, statSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { addFile } from '../saved-files.ts'

test('a file is copied under a safe name, never over another one, and only its owner can read it', () => {
  const dir = mkdtempSync(join(tmpdir(), 'files-')), from = join(dir, 'Screenshot 1 (a).png')
  writeFileSync(from, 'one')
  assert.deepEqual(addFile(dir, 'bot-x_', from), { ref: 'bot-x_/Screenshot_1__a_.png', name: 'Screenshot_1__a_.png' })
  assert.equal(addFile(dir, 'bot-x_', from).ref, 'bot-x_/Screenshot_1__a_-2.png')
  assert.equal(readFileSync(join(dir, 'bot-x_/Screenshot_1__a_.png'), 'utf8'), 'one')
  assert.equal(statSync(join(dir, 'bot-x_/Screenshot_1__a_.png')).mode & 0o777, 0o600)
})

test('an iPhone photo becomes a jpeg, and a folder, an empty or a lost file is refused with the reason', () => {
  const dir = mkdtempSync(join(tmpdir(), 'files-')), photo = join(dir, 'IMG.HEIC')
  writeFileSync(photo, 'x')
  assert.equal(addFile(dir, 'b_', photo, (_from, to) => writeFileSync(to, 'jpeg')).ref, 'b_/IMG.jpg')
  writeFileSync(join(dir, 'empty.txt'), '')
  mkdirSync(join(dir, 'folder'))
  assert.throws(() => addFile(dir, 'b_', join(dir, 'empty.txt')), /is empty/)
  assert.throws(() => addFile(dir, 'b_', join(dir, 'folder')), /is a folder/)
  assert.throws(() => addFile(dir, 'b_', join(dir, 'gone.png')), /not there/)
})
