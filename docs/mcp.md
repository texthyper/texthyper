# Texthyper MCP server

Texthyper speaks the [Model Context Protocol](https://modelcontextprotocol.io), so an AI assistant can read your library: list what you saved, search it, read an article as clean text, look through your highlights, save a link and highlight a passage. It runs on the same data as the [JSON API](https://texthyper.com/docs/api).

```
https://app.texthyper.com/mcp
Authorization: Bearer th_…   (or an OAuth access token)
```

Streamable HTTP, stateless (no session id, any server process answers). Two ways in:

- **OAuth sign-in** (ChatGPT, Claude, and any client that supports MCP authorization): the client is given only the address, finds the sign-in from the `401`, registers itself, and sends the user to log in and confirm. Connected apps are listed in Settings → API tokens and can be disconnected there.
- **A `th_` token** from Settings → API tokens (name it after the client, "Cursor" or "Claude Code", so you know which one to revoke), sent as a bearer token on every request.

## Connect a client

Setup for ChatGPT, Claude, Gemini, Grok, Mistral, Cursor, Claude Code, Codex and any other client is on the public page, [texthyper.com/mcp](https://texthyper.com/mcp) (`app/views/pages/mcp.html.erb`), so the snippets live in one place. To try the server by hand:

The listings in Claude's and ChatGPT's directories, and what their reviews expect of the tools, are in [directories.md](directories.md).

```sh
npx @modelcontextprotocol/inspector --cli https://app.texthyper.com/mcp --transport http \
  --header "Authorization: Bearer th_YOUR_TOKEN" --method tools/list
```

## Tools

| Tool | What it does |
| --- | --- |
| `list_articles` | Saved articles, newest first, metadata only. `state` (`unread` default, `liked`, `archived`, `all`), `folder` (name), `tag`, `limit` (≤ 100, default 20), `cursor`. |
| `search` | Full-text search over everything saved, archived included, best match first, each with a snippet. `query`, `limit` (≤ 50, default 10), `cursor`. |
| `read_article` | One article's text as Markdown with its metadata and highlights. Long articles come in parts of about 40,000 characters: pass `next_offset` back as `offset`. |
| `list_highlights` | Highlights and their notes: one article's in reading order (`article_id`), or the most recent across the library. `limit` (≤ 200, default 50), `cursor`. |
| `save_article` | Saves a URL (`url`, optional `title`, `folder` name, `tags` to add). Extraction runs in the background; `status` is `pending` until `read_article` can return the text. Saving a URL twice returns the article already saved. |
| `create_highlight` | Highlights a passage of a ready article (`article_id`, `quote`, optional `comment` and `color`). The quote is found in the article's text the way imported highlights are, so it shows up in the reader on every device. |
| `send_feedback` | Tells us about the server itself: `kind` (`missing_capability`, `confusing`, `unexpected_behavior`, `other`), `summary` (≤ 200 characters), optional `details` (≤ 4,000), `tool`, and `follow_up` when the user agreed to be contacted. Product feedback, not support. |

Articles carry `app_url`, the article's page in Texthyper. Nothing deletes or archives: the tools read, save and highlight. Results are compact JSON (in `structuredContent` and mirrored as text), without the HTML, image URLs and sync revisions the API returns.

Errors a model can act on (an unknown folder, a passage that isn't in the text, another account's article id) come back as tool errors with a sentence saying what to do. A missing, expired or revoked token gets `401` with `WWW-Authenticate: Bearer realm="Texthyper", resource_metadata="https://app.texthyper.com/.well-known/oauth-protected-resource/mcp"`.

## OAuth sign-in

An OAuth 2.1 authorization server on the app host ([Doorkeeper](https://github.com/doorkeeper-gem/doorkeeper), `config/initializers/doorkeeper.rb`), following the [MCP authorization spec](https://modelcontextprotocol.io/specification/latest/basic/authorization):

| | |
| --- | --- |
| Protected resource metadata (RFC 9728) | `/.well-known/oauth-protected-resource/mcp`, also without `/mcp` |
| Authorization server metadata (RFC 8414) | `/.well-known/oauth-authorization-server`; the issuer is `https://app.texthyper.com` |
| Dynamic client registration (RFC 7591) | `POST /oauth/registrations` (JSON). Public (`none`) and confidential (`client_secret_basic`, `client_secret_post`) clients; HTTPS redirect URIs, or loopback ones for native clients |
| Authorization | `GET /oauth/authorize`: authorization code with PKCE, `S256` only. Signed-out users log in or sign up with the emailed code first and come back to the consent page |
| Token | `POST /oauth/token` (form-encoded): `authorization_code` and `refresh_token` grants. Access tokens last 2 hours; each refresh returns a new refresh token, and the old one stops working once the new access token is used |
| Revocation (RFC 7009) | `POST /oauth/revoke` |

There is one scope, `mcp`, and every token has it. OAuth tokens only work on `/mcp`: the JSON API takes `th_` tokens alone. Tokens, refresh tokens and client secrets are stored as SHA-256 digests. Client ID Metadata Documents aren't supported; ChatGPT and Claude fall back to registration.

## Feedback

`send_feedback` is how an agent says a tool is missing, confusing or behaves unexpectedly. Its description, the server instructions and its result all say it isn't support and give hello@texthyper.com for account and data questions. Each one is a `McpFeedback` row for the user, with the token or OAuth app it came through, the client (the request's `clientInfo`, else its User-Agent) and the server's `VERSION`.

Against spam: 5 a day per account, a repeat of the same summary within a day is answered as accepted but not stored, the fields have length limits, and `users.mcp_feedback_blocked` stops an account from sending any.

A job files each one in Linear (Texthyper's Triage, the `Feedback` label), like article reports. The text comes from a language model that may have read untrusted pages, so the issue's title is ours alone and the agent's words sit in code blocks below our own fields, where a mention, link or image does nothing. It stays in Triage for a person to read and is never handed to an agent. When `follow_up` is set, we reply by hand to the account's address; the agent never supplies one.

## Limits

120 requests a minute per account (`429` with `Retry-After`). Each request is checked against the token, and revoking it (or disconnecting the app) in Settings stops the client at once. Registration is limited to 300 an hour per address: ChatGPT and Claude register from their own servers.

## Implementation

`McpController` (`POST/GET/DELETE /mcp` on the app host; the apex `/mcp` is the setup page) inherits the API's token authentication from `Api::V1::BaseController`, adds OAuth access tokens, and hands the request to the official Ruby SDK's `StreamableHTTPTransport` in stateless JSON mode. The tools are `McpServer::*` in `app/models/mcp_server/`, thin layers over the same models the API controllers use. A browser opening the endpoint is redirected to the setup page.

The OAuth side is `app/controllers/oauth/` (metadata, registration, and the consent page in the login layout) plus Doorkeeper's token endpoint. Settings lists apps with a live token (`Doorkeeper::Application.authorized_for`); Disconnect revokes that app's tokens and codes for the user (`Settings::ConnectedAppsController`).
