import { test, describe, beforeEach } from "node:test"
import assert from "node:assert/strict"

// A stand-in for the WebExtension APIs api.js uses: extension storage, and
// in Safari a native app that answers with its token.
const stored = {}
let appReply = null
const requests = []

globalThis.browser = {
  storage: {
    local: {
      async get(keys) {
        return Object.fromEntries([keys].flat().filter((k) => k in stored).map((k) => [k, stored[k]]))
      },
      async set(values) { Object.assign(stored, values) },
      async remove(keys) { for (const k of [keys].flat()) delete stored[k] }
    }
  },
  runtime: {}
}

globalThis.fetch = async (url, options) => {
  requests.push({ url, method: options.method, authorization: options.headers.Authorization })
  return new Response(null, { status: 204 })
}

const { settings, signOut, requestCode, setServer, normalizeServer, DEFAULT_SERVER } = await import("../web/api.js")

function inSafari() {
  globalThis.browser.runtime.sendNativeMessage = async (_app, message) => (message.type === "token" ? appReply : null)
}

beforeEach(() => {
  for (const k of Object.keys(stored)) delete stored[k]
  delete globalThis.browser.runtime.sendNativeMessage
  appReply = null
  requests.length = 0
})

describe("settings", () => {
  test("uses the stored token", async () => {
    stored.token = "own"
    stored.email = "me@example.com"
    inSafari()
    appReply = { token: "app", server: "https://texthyper.com" }
    assert.deepEqual(await settings(), { server: DEFAULT_SERVER, token: "own", email: "me@example.com", fromApp: false })
  })

  test("without a native app there is no token", async () => {
    assert.equal((await settings()).token, undefined)
  })

  test("in Safari it takes the app's token and keeps it", async () => {
    inSafari()
    appReply = { token: "app", email: "me@example.com", server: "https://texthyper.com" }
    const { token, email, fromApp } = await settings()
    assert.deepEqual({ token, email, fromApp }, { token: "app", email: "me@example.com", fromApp: true })
    assert.equal(stored.token, "app")
  })

  test("in Safari an app on the apex means the default server", async () => {
    inSafari()
    appReply = { token: "app", server: "https://texthyper.com" }
    assert.equal((await settings()).server, DEFAULT_SERVER)
  })

  test("in Safari it follows the app to its server, over one chosen here", async () => {
    await setServer("other.example.com")
    inSafari()
    appReply = { token: "app", server: "http://localhost:3000/" }
    assert.deepEqual(await settings(), { server: "http://localhost:3000", token: "app", email: undefined, fromApp: true })
    assert.equal(stored.server, "http://localhost:3000")

    await signOut()
    assert.deepEqual(requests, [])
    assert.equal((await settings()).server, "http://localhost:3000")
  })

  test("ignores an app's token that comes without a server", async () => {
    inSafari()
    appReply = { token: "app" }
    assert.deepEqual(await settings(), { server: DEFAULT_SERVER, token: undefined, email: undefined, fromApp: false })
    assert.equal(stored.token, undefined)
  })

  test("a failing native message means no token", async () => {
    globalThis.browser.runtime.sendNativeMessage = () => { throw new Error("no handler") }
    assert.equal((await settings()).token, undefined)
  })
})

describe("server", () => {
  test("is app.texthyper.com unless another is chosen", async () => {
    assert.equal(DEFAULT_SERVER, "https://app.texthyper.com")
    assert.equal((await settings()).server, DEFAULT_SERVER)
    await requestCode("me@example.com")
    assert.equal(requests[0].url, "https://app.texthyper.com/api/v1/login_codes")
  })

  test("a chosen server gets the login and every request after it", async () => {
    assert.equal(await setServer(" read.example.com/ "), "https://read.example.com")
    assert.equal((await settings()).server, "https://read.example.com")
    await requestCode("me@example.com")
    stored.token = "own"
    await signOut()
    assert.deepEqual(requests.map((r) => r.url), [
      "https://read.example.com/api/v1/login_codes",
      "https://read.example.com/api/v1/tokens/current"
    ])
    assert.equal((await settings()).server, "https://read.example.com")
  })

  test("cannot change while logged in", async () => {
    stored.token = "own"
    await assert.rejects(setServer("https://elsewhere.example.com"), /Log out/)
    assert.equal((await settings()).server, DEFAULT_SERVER)
  })

  test("rejects an address without a host", async () => {
    await assert.rejects(setServer("https://"), /server address/)
    assert.equal(stored.server, undefined)
  })

  test("normalizes what was typed", () => {
    assert.equal(normalizeServer("read.example.com"), "https://read.example.com")
    assert.equal(normalizeServer("  https://read.example.com///  "), "https://read.example.com")
    assert.equal(normalizeServer("http://localhost:3000/"), "http://localhost:3000")
    assert.equal(normalizeServer("localhost:3000"), "https://localhost:3000")
    assert.equal(normalizeServer("HTTPS://Read.Example.com/texthyper/"), "https://read.example.com/texthyper")
    assert.equal(normalizeServer("https://read.example.com/?a=1#b"), "https://read.example.com")
    for (const bad of ["", "   ", "/", "https://", "ftp://read.example.com", "two words", null, undefined]) {
      assert.equal(normalizeServer(bad), null, String(bad))
    }
  })
})

describe("signOut", () => {
  test("revokes the extension's own token", async () => {
    stored.token = "own"
    await signOut()
    assert.deepEqual(requests, [{ url: `${DEFAULT_SERVER}/api/v1/tokens/current`, method: "DELETE", authorization: "Bearer own" }])
    assert.equal(stored.token, undefined)
  })

  test("forgets the app's token without revoking it, and does not take it again", async () => {
    inSafari()
    appReply = { token: "app", server: "https://texthyper.com" }
    await settings()
    await signOut()
    assert.deepEqual(requests, [])
    assert.equal((await settings()).token, undefined)

    appReply = { token: "app-after-new-login", server: "https://texthyper.com" }
    assert.equal((await settings()).token, "app-after-new-login")
  })
})
