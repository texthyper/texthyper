import { Turbo } from "@hotwired/turbo-rails"

// fetch with the CSRF token and JSON in and out. A Turbo Stream response
// is rendered into the page.
export async function request(url, { method = "GET", body = null, accept = "application/json" } = {}) {
  const headers = {
    "X-CSRF-Token": document.querySelector("meta[name=csrf-token]")?.content,
    "X-Requested-With": "XMLHttpRequest",
    Accept: `${accept}, text/vnd.turbo-stream.html`
  }
  if (body !== null) headers["Content-Type"] = "application/json"

  const response = await fetch(url, { method, headers, body: body === null ? undefined : JSON.stringify(body), credentials: "same-origin" })
  const type = response.headers.get("Content-Type") || ""

  if (type.includes("turbo-stream")) {
    Turbo.renderStreamMessage(await response.text())
    return { ok: response.ok, status: response.status }
  }
  const data = type.includes("json") && response.status !== 204 ? await response.json() : null
  return { ok: response.ok, status: response.status, data }
}
