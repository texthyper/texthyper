<p align="center">
  <a href="https://texthyper.com"><img src="docs/readme-hero.png" alt="Texthyper on the iPhone Duo, opened: two pages of an article with highlights, the right page turning" width="840"></a>
</p>

# Texthyper

Texthyper is a read-it-later app. You save an article from anywhere, read it
without the clutter, and highlight what is worth keeping. Every article is
archived in full, so it is still yours when the original page changes or
disappears.

This is the code that runs [texthyper.com](https://texthyper.com) and its
apps: all of it, in one place. Made by [Marc Köhlbrugge](https://marc.io).

**Get it:** [Web](https://texthyper.com) ·
[iPhone and iPad](https://apps.apple.com/app/texthyper/id6827296855) ·
[Android](https://play.google.com/store/apps/details?id=com.texthyper.app) ·
[Chrome](https://chromewebstore.google.com/detail/texthyper/oaomlakimoeckgnjnanonhfgacaklkca) ·
[Firefox](https://addons.mozilla.org/firefox/addon/texthyper/) ·
[Raycast](https://www.raycast.com/marckohlbrugge/texthyper) ·
[ChatGPT, Claude and other assistants](https://texthyper.com/mcp)

<p align="center">
  <img src="docs/readme-screens.png" alt="The reading list on the web, an article with highlights on iPhone, and highlights and notes on iPhone" width="840">
</p>

## Your library stays yours

A reading list is years of your attention. You should never have to wonder
whether you can get it back out. Four things make sure you can:

- **Everything exports.** Settings → Library gives you one zip with every
  article, highlight and note, in formats other apps read: Pocket and
  Readwise CSV, JSON, Markdown, browser bookmarks, and a standalone HTML page
  per article with its images.
- **Articles are kept whole.** Texthyper stores the original HTML, the
  extracted text and the images of every page you save. The copy you read
  does not depend on the site it came from.
- **The code is public.** What you see here is what runs. If
  texthyper.com ever went away, you or anyone else could run it, under the
  [MIT license](LICENSE).
- **The apps are not tied to our server.** The iPhone, Android and browser
  apps can be pointed at another server, yours included, from their sign-in
  screens.

The [terms](https://texthyper.com/terms) add one more: if Texthyper ever
shuts down, you get at least 60 days' notice, and export keeps working until
the end.

## What it does

- **Save** from the browser extension, the share sheet on iPhone and Android,
  a bookmarklet, Raycast, an AI assistant, or by pasting a link. The
  extension sends the page as you see it, so articles behind a login save too.
- **Read** in a clean reader with themes, fonts and text settings, on the web
  and offline in the apps. Your place is remembered across devices.
- **Highlight and note** in five colours. Highlights survive a page being
  re-extracted, and every one can be shared as an image.
- **Organise** with folders, tags, likes and an archive, and find anything
  with full-text search.
- **Bring your library** from Pocket, Instapaper, Readwise, Matter, Omnivore,
  GoodLinks, wallabag, Raindrop, browser bookmarks, Kindle clippings or a
  plain list of links.
- **Take it elsewhere**: any article as an EPUB, a selection as a digest for
  your e-reader, and Kindle highlights made there come back in.
- **Use it from code**: a documented [JSON API](https://texthyper.com/docs/api)
  and an [MCP server](https://texthyper.com/mcp) so ChatGPT, Claude, Cursor and
  others can search and read what you saved, with tokens you control.

## What is in this repository

| Path | What it is | Built with |
|---|---|---|
| `app/`, `config/`, `db/`, `test/` | The web app, the archive, the JSON API and the MCP server | Ruby on Rails 8.1, PostgreSQL, Hotwire, Tailwind CSS |
| `lib/extractor/` | Turns a web page into a clean article ([how](docs/extraction.md)) | Node, Defuddle, Readability |
| `reader/` | Anchors and paints highlights; shared by the web reader and both mobile apps ([notes](reader/README.md)) | Plain JavaScript modules |
| `ios/` | The iPhone and iPad app, its share extension and the Safari extension ([notes](ios/README.md)) | Swift 6, SwiftUI, SwiftData |
| `android/` | The Android phone and tablet app ([notes](android/README.md)) | Kotlin, Jetpack Compose |
| `extensions/web/` | The browser extension for Chrome, Firefox and Safari ([notes](extensions/web/README.md)) | Manifest V3, no build step |
| `extensions/raycast/` | The Raycast extension | TypeScript |
| `plugins/chatgpt/` | The ChatGPT plugin package | JSON |
| `docs/` | The API as an [OpenAPI document](docs/openapi.yml), the [MCP server](docs/mcp.md) and the [assistant directories](docs/directories.md) | |

It is one repository on purpose. The reader code is shared by the web app and
both mobile apps, the iOS app builds the browser extension into itself, and
the API tests check every response against the OpenAPI document, so the parts
are tested and released together.

## How this repository works

The code is written in private and this repository is updated from it with
each release, as one commit. That is why there is little history here.

This is not a community project. Pull requests are not accepted and there is
no issue tracker. That is not a lack of interest in what you find: write to
hello@texthyper.com with a bug, a question or an idea and a person answers.
For security problems see [SECURITY.md](SECURITY.md).

You are free to read the code, learn from it, run it and build on it.

## Run it on your computer

Requirements: Ruby (version in `.ruby-version`, [mise](https://mise.jdx.dev)
installs it), PostgreSQL, Node 22+ (the article extractor runs in Node) and
libvips (thumbnails).

```sh
brew install postgresql@18 libvips
mise install
bin/setup
bin/dev
```

`bin/setup` installs gems and the extractor's npm packages, creates the
databases and loads the schema. `bin/dev` starts the web server, the Tailwind
watcher and the Solid Queue worker; the marketing page is at http://localhost:3000
and the app at http://app.localhost:3000 (the two hosts of production,
texthyper.com and app.texthyper.com). Sign
up with an email address; the login email (a six-digit code and a link) opens
in the browser through letter_opener. The check that a visitor is human
(Cloudflare Turnstile) and sending mail through Amazon SES are switched on by
Rails credentials (`turnstile` and `aws_ses`); without them the check is
simply off. The encrypted credentials files are not in the public repository.

In a git worktree (`../texthyper--<name>`) the databases get a `__<name>`
suffix automatically (`config/git_worktree.rb`), so parallel worktrees never
share a database.

### Tests and checks

```sh
bin/rails test            # unit, controller and API request tests
bin/rails test:system     # Capybara system tests (headless Chrome)
bin/rubocop
bin/brakeman --no-pager
npm test                  # the shared reader module (reader/test)
```

## Run your own in production

You can host Texthyper yourself, and the apps will talk to your server. It is
worth knowing what to expect before you do.

The code is public as an escape hatch: if our server ever goes away, your
reading does not go with it. Self-hosting is not what Texthyper is built
around. The work goes into making the hosted version at
[texthyper.com](https://texthyper.com) better, quickly, and that comes before
making it easy to install elsewhere. So there is no installer, no upgrade
guide and no promise that a release won't change how it is set up.

If that suits you, you are welcome to it. Here is what it takes.
[texthyper.com](https://texthyper.com) runs this code as one container
(`Dockerfile`), web and background jobs together, deployed with
[Kamal](https://kamal-deploy.org). Our own deploy configuration and secrets
are kept outside this repository. You need:

- PostgreSQL with four databases, given as `DATABASE_URL`, `CACHE_DATABASE_URL`,
  `QUEUE_DATABASE_URL` and `CABLE_DATABASE_URL`.
- `SECRET_KEY_BASE` (or your own credentials file and `RAILS_MASTER_KEY`),
  `HOST` (the apex domain; the app is served on `app.` under it) and
  `SOLID_QUEUE_IN_PUMA=true` to run the jobs inside the web process.
- A volume at `/rails/storage` for the archived pages and images.
- A way to send the login emails: `aws_ses` in the credentials, or change
  `config/environments/production.rb` to your own mail server. With SES, set
  `SES_TOPIC_ARN` to the SNS topic that posts bounces to `/webhooks/ses/notify`.
- `ALLOW_SIGNUPS=false` closes sign-up once your own account exists.
- `SENTRY_DSN`, if you want errors reported to a Sentry project of your own.
  Without it, none are reported.

## License

[MIT](LICENSE). The Texthyper name and logo are not part of the license:
please give a fork or your own instance another name. The bundled fonts in
`vendor/fonts/` come under the SIL Open Font License (texts next to them). The
logos of other apps and browsers shown in the interface belong to their
owners.
