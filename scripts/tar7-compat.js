'use strict'
// The parts of the tar 7 API that npm 12 uses, on top of tar 8.
//
// npm 12 bundles tar 7, whose CVEs are only fixed in tar 8. tar 8 replaced
// the Minipass streams of tar 7 with promises and web streams, so npm cannot
// load it directly. fetch-npm.sh points npm's `require('tar')` calls here.
// scripts/test-npm.sh checks the result against an unmodified npm.
const { EventEmitter, once } = require('node:events')
const { readFileSync } = require('node:fs')
const { PassThrough, Writable } = require('node:stream')
const { Minipass } = require('minipass')
const tar = require('tar')

const toBuffer = b => Buffer.from(b.buffer, b.byteOffset, b.byteLength)

// tar 7 let onWriteEntry point an entry at another file through `absolute`
// and `stat`. In tar 8 the body is already open, so replace it instead.
const writeEntryHook = hook => async entry => {
  const { path, absolute } = entry
  const view = { path, absolute, stat: { size: entry.size, nlink: 1 } }
  await hook(view)
  if (view.absolute !== absolute) {
    entry.type = 'File'
    entry.linkpath = undefined
    entry.body = readFileSync(view.absolute)
    entry.size = entry.body.length
  }
}

// Returns a Minipass stream of the archive, or a promise with `file`.
const create = (opts, files) => {
  const options = { ...opts }
  if (opts.onWriteEntry) {
    options.onWriteEntry = writeEntryHook(opts.onWriteEntry)
  }
  const source = tar.create(options, files)
  if (opts.file) {
    return source
  }
  const out = new Minipass()
  const pump = async () => {
    for await (const chunk of source) {
      if (!out.write(toBuffer(chunk))) {
        await once(out, 'drain')
      }
    }
    out.end()
  }
  pump().catch(er => out.emit('error', er))
  return out
}

// Returns a Writable that finishes when every entry is on disk, or a promise
// with `file`.
const extract = (opts, files) => {
  if (opts.file) {
    return tar.extract(opts, files)
  }
  const input = new PassThrough()
  // Failures reach the caller through `done`, never through `input`.
  input.on('error', () => {})
  const done = tar.extract({ ...opts, input }, files)
  const out = new Writable({
    write: (chunk, encoding, cb) => {
      input.write(chunk, encoding, () => cb())
    },
    final: cb => {
      input.end()
      done.then(() => cb(), cb)
    },
    destroy: (er, cb) => {
      input.destroy(er ?? undefined)
      cb(er)
    },
  })
  done.catch(er => out.destroy(er))
  // tar 7 emitted 'end' here; a Writable only emits 'finish'.
  out.on('finish', () => out.emit('end'))
  return out
}

// Returns an object whose end(buffer) reads the whole archive synchronously.
const list = (opts, files) => {
  if (opts.file) {
    return tar.list(opts, files)
  }
  const { onentry, filter, ...options } = opts
  const out = new EventEmitter()
  const adapt = entry => {
    entry.concat = async () => toBuffer(entry.bytes())
    return entry
  }
  options.onEntry = entry => {
    adapt(entry)
    // npm reads the body inside its filter, which tar 8 only allows here.
    if ((filter && !filter(entry.path, entry)) || !onentry) {
      return
    }
    const events = new EventEmitter()
    entry.on = (name, fn) => {
      events.on(name, fn)
      return entry
    }
    entry.resume = () => entry
    onentry(entry)
    if (events.listenerCount('data')) {
      events.emit('data', toBuffer(entry.bytes()))
    }
    events.emit('end')
  }
  out.end = data => {
    try {
      tar.listSync({ ...options, input: data }, files)
    } catch (er) {
      out.emit('error', er)
    }
    return out
  }
  return out
}

module.exports = {
  create, c: create,
  extract, x: extract,
  list, t: list,
}
