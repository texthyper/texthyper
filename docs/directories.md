# The Claude and ChatGPT directories

Texthyper's MCP server (docs/mcp.md) is listed in [Claude's Connectors Directory](https://claude.ai/directory/texthyper) and [ChatGPT's Plugins Directory](https://chatgpt.com/plugins/plugin_asdk_app_6af9dcaa4a188191a0312135b9ae3a9e), so people can add it without pasting the address. The links live in `config/texthyper.yml`. Both listings point at `https://app.texthyper.com/mcp` and sign in with OAuth and dynamic client registration.

## What the reviews look at

Both read the tool list from the live server, so these are part of the contract with the directories (`test/controllers/mcp_controller_test.rb` checks them):

- Every tool has a `title`, repeated as `annotations.title` (where Claude's portal looks for it), and explicit `readOnlyHint`, `destructiveHint`, `idempotentHint` and `openWorldHint`. The write tools only add (a saved article, a highlight, feedback), so `destructiveHint` is false. `save_article` is the one open-world tool: it fetches the address it is given.
- Every tool declares an `outputSchema` that its `structuredContent` matches, and `_meta.securitySchemes` (OAuth, scope `mcp`). ChatGPT's scan wants both per tool.
- Descriptions say what the tool does and when to use it, and nothing else. No instructions to call other tools unprompted.
- Errors are sentences the model can act on, never a bare status.

Tool changes need no resubmission in either directory: Claude reads the tools at the next connection, and OpenAI rescans daily (Rescan in the dashboard forces it). Changing the listing text does: Claude in the portal, ChatGPT by uploading a new ZIP.

## ChatGPT

The package is `plugins/chatgpt/`: `plugin.json` (listing text, the five positive and three negative test cases), `mcp.json` (the server and its sign-in), the logo and one skill. Build the ZIP with the files at its root:

```sh
(cd plugins/chatgpt && zip -r ../../tmp/texthyper-chatgpt-plugin.zip . -x '.*')
```

Submitting, at https://platform.openai.com/plugins (needs a verified developer identity, and a project that isn't on EU data residency):

1. Upload new or existing plugin, pick the developer identity, upload the ZIP.
2. Under MCPs, Connect. The dashboard shows a domain challenge token, which `Oauth::OpenaiChallengesController` serves as plain text at `https://app.texthyper.com/.well-known/openai-apps-challenge`. The token stays the same for this plugin; a new plugin would get a new one. Verify Domain, then authorize and wait for the tool scan.
3. Under Review information, Reviewer credentials: choose "Magic link or email code", with app.texthyper.com/login as the login URL. Supporting content: the URL of a short screen recording of the plugin in use. The one submitted with 1.0.0 is `public/chatgpt-plugin-demo.mp4`, recorded with only a demo account connected in ChatGPT.
4. Submit for review, accept the attestations. Once approved, open the version and Publish plugin: approval alone doesn't publish it. 1.0.1 was approved and published by 2026-11-24.

## Claude

Submitted at https://claude.ai/directory/manage, Submit new, MCP connector. The portal reads the tools from the server; the rest is typed in:

- **Server name**: Texthyper
- **One-liner**: Ask Claude about the articles you saved to read later, and save and highlight more.
- **Description**: Texthyper is a read-it-later app: it keeps the articles you save from the web as clean text, with your highlights and notes. With this connector Claude can list your reading list, search everything you saved by topic, title or author, read an article to summarize or quote it, and show the passages you highlighted. It can also save a link for later, with a folder and tags, and highlight a passage with a note. It can't delete or archive anything, and it only reaches your own library. You need a Texthyper account, which you can create at texthyper.com.
- **Categories**: Productivity, plus whichever of the portal's list fits reading and research
- **Documentation URL**: https://texthyper.com/mcp
- **Privacy policy URL**: https://texthyper.com/privacy
- **Support contact**: hello@texthyper.com
- **Icon**: `public/icon.png`
- **URL slug**: `texthyper` (permanent once published)
- **Use cases**: catching up on a reading list, finding something you saved, summarizing or comparing saved articles, reviewing highlights, saving links from a conversation. Reads and writes. Setup: a Texthyper account.
- **Company**: Killbridge Ventures Pte. Ltd., https://texthyper.com
- **Authentication**: always required, OAuth sign-in, clients register themselves (DCR)
- **Data handling**: our own API. No health data, no sponsored content.
