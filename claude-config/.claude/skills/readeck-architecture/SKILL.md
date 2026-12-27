---
name: "readeck-architecture"
description: "Only when the person asks to build an app the way Readeck is built, or asks how Readeck works inside. Explains Readeck's architecture (one Go program, chi, goqu on SQLite or PostgreSQL, templ templates with Turbo and Stimulus, background tasks, zip storage, tokens, permissions) with every library, the good patterns to follow, what to leave out, and a step-by-step plan for a new app. Never use it by default."
---

# Building an app like Readeck

**Which version this describes.** Readeck 0.23.6 (2026-11-21), the version on read.leevant.com. The library list, settings, start-up,
security headers, page saving, build file and changelog were read from 0.23.6 itself. Codeberg was failing on 2026-12-27, so the rest (database, forms,
sessions, tokens, task queue, routes, frontend code) was read from the older checkout `~/Code/ToRead/readeck` (commit b9be5b20, between
0.21.4 and 0.22) and corrected with the changelog. Parts that come only from the older code are marked **(older code)**. Before
relying on a small detail there, update the checkout and look.

- This file: how it is built, and the plan to follow.
- `LIBRARIES.md`: every library, its version, what it does there, and whether a new app needs it.

**Licence:** Readeck is **AGPL-3.0**. Copying its code, even one package, into an app that people use over a network means
offering them that app's source. Follow the ideas and write the code fresh. The libraries have their own licences.

## The idea in one paragraph

One Go program does everything: web pages, JSON API, background work, command line. Templates, CSS, JavaScript, icons,
translations, database migrations and help pages are embedded in it, so installing means copying one file. Data is one folder: a
SQLite file and one zip per saved page. The server sends finished HTML; Turbo swaps parts of the page and small Stimulus
controllers add behaviour, so there is no separate frontend app. PostgreSQL and Redis are optional, chosen by a setting.

**A good fit for:** self-hosted tools, internal apps, one server, small teams, content and forms.
**A poor fit for:** offline-first apps, very interactive screens (editors, drag-heavy boards), many servers writing at once
on SQLite.

## Folders

```
main.go            calls app.Run()
configs/           settings struct, defaults, TOML + environment, key derivation, encryption helpers
internal/          the app itself, one package per area
  app/             commands: serve, worker, migrate, user, export, import, cleanup, healthcheck
  server/          router, middleware, sessions, auth providers, caching, errors, template rendering, urls/
  auth/            users, tokens, signin, onboarding, oauth2 (for apps), oidc (sign in with another service)
  acls/            roles and permissions (policy.conf)
  db/              connection, drivers, migrations, custom column types, query helpers
  bus/             event bus, task manager, key/value store
  bookmarks/       the main area: models, filters, routes/, tasks/, converter/, importer/, dataset/
  dashboard/ profile/ admin/ docs/ opds/ email/ metrics/ sessions/ assets/ httpclient/ portability/ searchstring/
pkg/               reusable parts that know nothing about the app: forms, extract, archiver, superbus, zipfs, img, epub,
                   annotate, bleach, base58, totp, timetoken, http/{csp,securecookie,accept,forwarded,request}
components/        HTML as templ components, compiled to Go (added in 0.23; before that Jet files in assets/templates)
assets/            www/, the built CSS, JavaScript, icons and fonts, embedded
web/               frontend source: src/ (Stimulus, TypeScript), ui/ (Sass, Tailwind plugins, fonts), media/ (icons)
locales/ docs/     translations (gettext), help pages and OpenAPI description
tools/             build helpers
```

The rule that keeps it tidy: **`pkg` never imports `internal`**. Each area has `SetupRoutes(server)`, and
`internal/app/serve.go` lists them all, so that one file shows the whole app.

## Life of a request

Router: chi. Middleware, in this order:

1. recover from panics
2. base URL, trusted proxies, request ID
3. request log (`log/slog`)
4. metrics
5. security headers and a fresh CSP nonce
6. gzip for text (minimum 1 KB, with random padding against BREACH)
7. `Cache-Control: private`
8. clean paths (308 redirect)
9. choose the auth provider
10. language
11. error pages: a plain-text error becomes HTML, JSON or text depending on `Accept`
12. refuse cross-site embedding by the `Sec-Fetch-*` headers

Signed-in routes add: CSRF check, session, require a user, language and error pages again (now knowing the user). Then each route
adds its permission and small loaders:

```go
r.With(server.WithPermission("api:bookmarks", "read"), api.withBookmark).Get("/{uid:[a-zA-Z0-9]{18,22}}", api.bookmarkInfo)
```

**Loader middleware is the pattern to copy.** `withBookmark` reads the ID, loads the row *for this user*, answers 404 if it is
missing, and puts it in the request context. Handlers only handle. `pkg/ctxr` gives typed context getters and setters.

**One API, two faces.** `/api/bookmarks` (JSON) and `/bookmarks` (HTML) share the same loaders and forms; the views router
embeds the API router. The web pages therefore use the same rules as outside programs.

Start-up detail: 5 second header timeout, 1 MB headers, HTTP/2 without TLS (h2c) behind a proxy, own TLS and client certificates
if set, unix socket support, 5 second graceful stop, then the workers stop.

## Database (older code)

- `database/sql` with **goqu**, a query builder. No ORM and no code generation. Rows scan into structs with `db` tags.
- Drivers chosen by the address: `sqlite3:` or `postgres:`. SQLite is `mattn/go-sqlite3` with cgo, or
  `modernc.org/sqlite` without it, by build tags behind one small `Connector` interface.
- While running, `ANALYZE` runs from time to time so SQLite keeps choosing good indexes (0.23).
- SQLite settings: WAL, foreign keys on, `synchronous=NORMAL`, `busy_timeout=5000`, `_txtlock=immediate`, `secure_delete`,
  `temp_store=memory`, large mmap and cache, **at most 2 open connections**. The immediate lock avoids "database is locked" when a read
  turns into a write.
- **Managers**: `Bookmarks.Create / Query / GetOne(...)`. `Query()` returns an open query that filters and paging extend.
- Every row has a number `id` (inside) and a `uid`, a UUID in base58 (22 characters), which is all that URLs and the API show.
- Lists such as labels, authors, files and highlights are JSON columns with small Go types that scan themselves.
- **Migrations**: a numbered Go list; each entry is an SQL file per database or a Go function. All run in one
  transaction at start. A new database gets the full `schema.sql` and every migration is marked as done. So a schema change is written
  twice: in the migration and in `schema.sql`.

Tables: `migration`, `user`, `token`, `credential`, `bookmark`, `bookmark_removed` (so synced apps learn of deletions),
`bookmark_collection` (saved filters), `bookmark_idx` (search).

**Search**: SQLite FTS5 kept in step by triggers, words without accents (`unicode61 remove_diacritics 2`), ranked by `bm25` with the title
weighing most. PostgreSQL has its own version. `searchstring` parses `"exact phrase"`, `-word` and `label:x`. Sorting ignores
accents through a custom collation.

## Files (older code)

Each saved page is one zip: `data/bookmarks/<2 letters>/<uid>.zip` with `index.html`, `img/`, `_resources/`, `props.json`, `log`.
`zipfs` streams a file **straight out of the zip** to the browser. Backup is copying the folder; deleting is one file. Media under
`/bm` need no sign-in (the long random name is the secret), so no session cookie is sent, and they get a `default-src 'none'` policy and
a one-year cache.

## Background work

`pkg/superbus` (older code) is about 600 lines: an event manager, a key/value store and a task manager.

- `memory://` (default): Go channels and a map, workers inside the web process.
- `redis://`: the same interface, with separate `readeck worker` processes.
- A task has a name, a payload (JSON in the older code; 0.22.3 moved its internal data to CBOR) and an optional **delay**. Deleting waits 20 seconds and can be cancelled: that
  is the "undo" button.
- A panic in a task is caught and logged; the save task always leaves the row "loaded" or "error", never "loading".
- **Limit:** with `memory://` a restart loses waiting tasks, and there are no automatic retries. If a job must not be lost,
  use a jobs table in the same database instead.

The page shows progress simply: a Turbo frame reloads every few seconds until the "loading" marker is gone. No websockets.

## Saving a web page (its main feature)

`pkg/extract` runs a list of small **processors** over steps: start, body, dom, finish, postprocess, done. Order: user scripts, meta
tags and oEmbed, redirects, picture and favicon, site rules, author and date, main text, next pages, maths and inline SVG,
readability, clean-up, links, save, then titles of linked pages (10 at a time). User scripts run in goja, a JavaScript engine in Go.
The big shared FiveFilters rule set was removed in 0.23.

The fetcher sends browser-like headers, checks the target address against `denied_ips`, supports a proxy per site, and keeps a
cache so the browser extension can hand over pages it already has. Pictures: at most 2 processed at once; GIF, JPEG and PNG kept, others
converted.

**If your app fetches addresses that users type**, copy this part of 0.23: this machine, private, link-local and `0.0.0.0/8` ranges are all
refused by default, and since 0.23.6 the check happens **while connecting**. Checking the name first and connecting later is
the mistake they fixed, because a name can resolve differently the second time. In Go, use `net.Dialer.Control`.

## Signing in and permissions

- **Two providers, first match wins**: token (`Authorization: Bearer`, or as the Basic password), then session cookie. **OIDC** sign-in
  (Google, Authentik, Keycloak and others) was added in 0.23 and replaced sign-in by proxy headers.
- **Passwords**: passlib (`Defaults20180601`), upgraded on sign-in when the scheme is old. **Second factor**: TOTP, its secret encrypted
  in the database.
- **Session**: everything is in one encrypted cookie; no session table. Each user has a random `seed`, also in the cookie:
  changing it signs out every device.
- **Keys**: one `secret_key` in the settings, and HKDF-SHA256 makes a separate key for each use (tokens, session, TOTP, OAuth).
- **API tokens**: the token ID plus a keyed BLAKE2b signature, in base58. The signature is checked before touching the database, and the
  database never holds the usable token.
- **OAuth 2**: apps register themselves, code flow and device code flow, clients live 10 minutes.
- **Permissions**: `policy.conf` lists object and action pairs, groups them as `user`, `staff`, `admin`, and reuses the same
  pairs as token scopes. A token can never do more than its user. Templates ask `hasPermission("bookmarks", "write")`.
- **CSRF**: Go's own `http.CrossOriginProtection` (needs Go 1.25 or newer), no hidden form tokens. Token requests are exempt.
- **CSP** on every page with a nonce for scripts and styles, also as an HTML meta tag so a proxy cannot loosen it; violations are
  reported to `/logger/csp-report`.

## Forms, errors, cache, mail, languages

- `pkg/forms` (older code; 0.23 has a new type-safe version with the same idea): a form is a list of typed fields with cleaners and validators, filled from a web form **or** JSON, and it
  returns the same errors either way (422).
- ETag and Last-Modified come from the row, the user, the session and the build time. Pages answer 304 when nothing changed, and
  the cache is skipped once when a message must be shown.
- Mail: go-mail, with templates written in Markdown and turned into HTML and text.
- Languages: gettext `.po` files, compiled and embedded; `gettext()` works the same in Go and templates.
- Settings: TOML, then `READECK_*` environment variables, then flags. The file and the secret key are made on first start.
- Logs: `slog`, as JSON, text or colour. Metrics: Prometheus, on a separate port, off by default.

## Frontend

- **templ components** (`.templ` files compiled to Go): typed parameters, escaping by context, and mistakes found when building. `make templ`
  generates the Go files, and they are not committed. 0.23 rewrote all pages from Jet to this.
- **Turbo 8** for page changes and partial updates. A handler checks the `X-Turbo` header and answers with `<turbo-stream>`
  pieces rendered from the same component template as the full page.
- **Stimulus 3**: about 28 small controllers, about one behaviour each (menu, dialog, clipboard, theme, scroll progress).
- **Tailwind 3 with Sass**: utility classes in templates, and named parts (`.btn`, `.bookmark-card`) in Sass.
- **Colours are CSS variables** as `R G B`, used by Tailwind as `rgb(var(--color-x) / alpha)`. Dark mode is the class `dark` on `<html>`, set
  before drawing, with three choices: system, dark, light. A small PostCSS plugin makes 11 shades from one colour.
- Icons come from Iconify packages (Boxicons, Material Design Icons, Solar). Fonts are self-hosted.
- TypeScript 6 with ES modules, checked by `tsc --noEmit`. Gulp with esbuild: bundle, minify, put a hash in file names, write `manifest.json`, and pre-compress to gzip and Brotli. The Go
  program looks names up in the manifest and caches them for a year.

## Build, test, release

- `make setup`, `make all`, `make dev` (watchers for templ, web, help pages; `air` rebuilds the Go part), `make test`, `make lint`.
- Build tags: `netgo osusergo sqlite_omit_load_extension sqlite_foreign_keys sqlite_json1 sqlite_fts5 sqlite_secure_delete`, with
  `-trimpath -s -w`. Version and date are set with `-ldflags -X`.
- xgo cross-compiles Linux, macOS, Windows and FreeBSD. The container is busybox, the program and CA certificates, made with buildah.
- Tests start the real app on an in-memory SQLite with a fake bus and fake mail, and call the real routes (`internal/testing`).
  golangci-lint with gosec, staticcheck, revive and gofumpt. CI is Forgejo Actions.

## Do it, change it, skip it

| Keep | Change for a new app | Skip until needed |
|---|---|---|
| One program, everything embedded | Gulp: use Vite, or esbuild and the Tailwind CLI | PostgreSQL and Redis support |
| chi, slog, loader middleware | JSON payloads are fine: CBOR gains little in a small app | OAuth server, OPDS, EPUB, e-mail sharing |
| SQLite in WAL, 2 connections, FTS5 | goqu: sqlc or plain SQL is also fine | User scripts in goja |
| `uid` outside, `id` inside | Tasks that must survive a restart: a jobs table | Metrics, OIDC |
| API and pages on the same loaders | passlib is old: argon2id from `golang.org/x/crypto` | Two SQLite drivers: choose one |
| HKDF keys, signed tokens, CSP nonce, seed | Tailwind 3: use the current version | Documentation built into the app |
| Turbo, Stimulus, CSS variables | Three icon sets: choose one | Migrations written for two databases |

## Plan for a new app

Each step ends with something that runs. Commit after each.

1. **Skeleton.** `main.go`, `configs`, `internal/{app,server,db}`, `pkg`, `web`, `assets`. Settings from file and environment, slog, `serve`
   command, graceful stop, `/healthz`. *Check: starts, stops, says its version.*
2. **Database.** Open SQLite with the settings above, migrations at start, first table with `id`, `uid`, `created`, `updated`. *Check: a new
   and an already migrated database end with the same schema.*
3. **Pages.** Base layout in templ, asset manifest, Tailwind with colour variables, theme switch, CSP nonce, error pages. *Check: no CSP errors
   in the browser; both themes.*
4. **Users.** First-run page that makes the admin, sign-in, encrypted cookie, seed, CSRF, `user` and `admin` groups. *Check: a second user cannot
   open the first user's rows by typing their address.*
5. **Main area, whole path.** Model and manager, form, loaders, JSON API, HTML pages, permissions, tests for both. *This becomes the example for every
   later area.*
6. **Interaction.** Turbo frames and streams, the first Stimulus controllers. *Check: the forms still work with JavaScript off.*
7. **Background work.** Task manager with a panic guard, delay for undo, visible state on the row. *Check: kill the program in the middle of a task and
   see what is left.*
8. **Search and lists.** FTS5 with triggers, filters, paging, ETag.
9. **API tokens** with scopes, and a written API description.
10. **Ship.** Release build, systemd service, Caddy in front, a backup that uses SQLite's own backup or `VACUUM INTO` (copying a live file is
    not safe), restore tried once.

`~/Code/readeck-server/deploy` has a hardened systemd service, a Caddy block and an install script that can be adapted for step 10.
For the look, use the `navidrome-style` or `lichess-style` skill if the person asks for one.
