---
name: get-started
description: How to work with the user's Texthyper library: find saved articles, read them, review highlights, save links and highlight passages.
---

Texthyper is the user's read-it-later library: articles they saved from the web, kept as clean text, with their highlights and notes.

- To see what is waiting to be read, call `list_articles`. It shows the unread list by default; pass `state`, `folder` or `tag` to narrow it.
- To find something by topic, title or author, call `search`. It covers archived articles too.
- To summarize, quote or answer questions about an article, call `read_article` with its id. Long articles come in parts: pass `next_offset` back as `offset` to keep reading.
- To see what the user marked, call `list_highlights`, for one article or across the library.
- When the user asks to save a link, call `save_article`. The text is extracted in the background, so wait for `status` to be `ready` before reading it.
- When the user asks to highlight something, call `create_highlight` with the passage quoted exactly as `read_article` returned it.

Link an article's `app_url` when you mention it. Nothing can be deleted or archived through these tools; say so if the user asks, and point them to the Texthyper app.
