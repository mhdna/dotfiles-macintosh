# Readeck's libraries

Versions are from `go.mod` and `web/package.json` at tag 0.23.6. "Used in" was found by searching imports in the older checkout
(see the note in `SKILL.md`), except the ones marked *new*, which came after it. Last column: does an ordinary new app need it?
**Yes** = take it, **If** = only for that feature, **Swap** = the job is needed but something else is a better start today.
Versions move: check the current release before using one.

## Go: server and settings

| Library | Version | What it does there | New app |
|---|---|---|---|
| Go | 1.27.4 in go.mod | log/slog, embed, crypto/hkdf, CrossOriginProtection, HTTP/2 without TLS | Yes |
| go-chi/chi/v5 | 5.5.0 | router, route groups, middleware | Yes |
| a-h/templ *new* | 0.3.1118 | HTML components compiled to Go | Yes |
| klauspost/compress | 1.20.5 | gzip of answers with BREACH padding (`gzhttp`) | Yes, or let Caddy do it |
| cristalhq/acmd | 0.12.0 | commands: serve, user, migrate and so on | Yes, or plain `flag` |
| komkom/toml | 0.1.2 | reads the TOML file as JSON, so one set of struct tags is enough | Swap: BurntSushi/toml or pelletier/go-toml |
| caarlos0/env/v11 | 11.4.2 | `READECK_*` variables into the settings struct | Yes |
| phsym/console-slog | 0.3.1 | coloured logs while developing | If |
| golang.org/x/net | 0.63.0 | HTML parser, public suffix list, international domain names | If |
| golang.org/x/sync | 0.25.0 | errgroup for parallel work, semaphore for pictures | Yes |
| golang.org/x/term | 0.48.0 | hidden password typing in commands | If |
| prometheus/client_golang | 1.25.0 | metrics on their own port | If |

## Go: data

| Library | Version | What it does there | New app |
|---|---|---|---|
| doug-martin/goqu/v9 | 9.27.0 | query builder for SQLite and PostgreSQL | Yes, or sqlc or plain SQL |
| mattn/go-sqlite3 | 1.14.54 (pre-release) | SQLite, needs a C compiler; the normal choice | Yes, one of these two |
| modernc.org/sqlite | 1.62.0 | SQLite in pure Go, for builds without C | Yes, one of these two |
| jackc/pgx/v5 | 5.13.0 | PostgreSQL | If |
| redis/go-redis/v9 | 9.23.0 | task queue and store across processes | If |
| fxamacker/cbor/v2 *new* | 2.10.0 | compact internal data format | No |
| google/uuid | 1.6.0 | IDs, shown in base58 by its own `pkg/base58` | Yes |

## Go: sign-in and safety

| Library | Version | What it does there | New app |
|---|---|---|---|
| hlandau/passlib | 1.0.11 | password hashes, upgraded at sign-in | Swap: argon2id from x/crypto |
| golang.org/x/crypto | 0.59.0 | XChaCha20-Poly1305 for cookies and secrets, BLAKE2b token signatures | Yes |
| coreos/go-oidc/v3 *new* | 3.21.0 | sign in with another service | If |
| golang.org/x/oauth2 *new* | 0.38.0 | the OAuth part of that | If |
| go-jose/go-jose/v4 *new* | 4.1.9 | signed tokens (JWT); surely for OIDC, use not checked | If |
| skip2/go-qrcode | 2020 | QR code for the second factor and sharing | If |

Its own small packages, not libraries: `securecookie`, `csp`, `totp`, `accept`, `forwarded`, `bleach` (HTML cleaner).

## Go: web pages and content

| Library | Version | What it does there | New app |
|---|---|---|---|
| readeck/go-readability/v2 | 2.1.3 | finds the main text of a page (from Mozilla Readability) | If |
| go-shiori/dom | 2023 | DOM helpers over x/net/html | If |
| antchfx/htmlquery, xmlquery | 1.3.7, 1.5.2 | XPath for HTML and XML | If |
| andybalholm/cascadia | 1.3.5 | CSS selectors (now used directly) | If |
| dop251/goja, goja_nodejs | late 2026 | runs user scripts, JavaScript in Go | If |
| tdewolff/parse/v2 | 2.25.0 | reads CSS when archiving a page | If |
| gobwas/glob | 1.1.0 | patterns in metadata names | If |
| gabriel-vasile/mimetype | 1.4.16 | file type from content | Yes, for uploads |
| itlightning/dateparse *new* | 0.2.1 | dates in unknown formats; replaced araddon/dateparse | If |
| JohannesKaufmann/html-to-markdown/v2 | 2.5.2 | Markdown export, text part of mail | If |
| yuin/goldmark, goldmark-meta, goldmark-figure | 1.8.7, 1.1.0, 1.4.0 | Markdown to HTML for mail and help pages | If |
| wyatt915/treeblood | 0.1.16 | LaTeX maths to MathML | No |
| gopkg.in/yaml.v3 | 3.0.1 | front matter in exports, API description | If |

## Go: pictures, mail, languages

| Library | Version | What it does there | New app |
|---|---|---|---|
| anthonynsimon/bild | 0.17.1 | resize and adjust pictures | If |
| golang.org/x/image | 0.48.0 | WebP, BMP, TIFF reading | If |
| sergeymakinen/go-ico | 1.0.0 | favicons | No |
| wneessen/go-mail | 0.8.2 | sending mail | If |
| aymerick/douceur | 0.2.0 | puts CSS inline for mail | If |
| leonelquinteros/gotext | 1.8.0 | gettext translations | If more than one language |
| golang.org/x/text | 0.44.0 | language matching, accents, character sets | If |

## Go: tests

`stretchr/testify` 1.12.1, `jarcoal/httpmock` 1.4.2 (fake websites), `kinbiko/jsonassert` 1.2.0 (JSON comparison),
`pmezard/go-difflib` 1.0.0. A new app usually needs only testify, or nothing.

Everything else in `go.mod` is indirect: libraries of these libraries, brought in by Go on its own.

## Frontend

| Library | Version | What it does there | New app |
|---|---|---|---|
| @hotwired/turbo | 8.0.23 | page changes and partial updates | Yes |
| @hotwired/stimulus | 3.2.2 | small behaviours | Yes |
| tailwindcss | 3.4.19 | utility classes | Yes, current version |
| sass | 1.108.2 | named parts of the styles | If: current Tailwind and plain CSS may be enough |
| hls.js | 1.7.4 | video streams | If |
| @fontsource and @fontsource-variable packages | 5.3.0 | self-hosted fonts: Public Sans (interface), Lora (reading), JetBrains Mono (code), DejaVu Math, and reader choices Inter, Literata, Merriweather, IBM Plex Serif, Atkinson Hyperlegible. Luciole is in the repo | One or two |
| @iconify-json bx, bxl, bxs, mdi, solar; @iconify/tools | 1.2.x, 5.0.14 | icons | One set |
| culori, open-color | 4.0.2, 1.9.1 | makes colour scales | If |
| rapidoc (file in `web/vendor`, older code) | not checked | API help page | If |

Build tools: gulp 5 with gulp-esbuild, gulp-postcss, gulp-sass, gulp-hash-filename, gulp-rename, gulp-sourcemaps; esbuild 0.28 with
esbuild-plugin-stimulus; postcss 8.5 with postcss-import, postcss-copy, postcss-preset-env, postcss-value-parser; cssnano 8; helpers del, through2, vinyl,
ordered-read-streams. **Swap** all of it for Vite, or for esbuild and the Tailwind command.
Checks: TypeScript 6, ESLint 10 with typescript-eslint, Prettier 3.10.

## Tools outside the app

GNU make, air (rebuild on change), golangci-lint 2, govulncheck, xgo (builds for other systems), buildah and skopeo (container), Python with Babel
(translations), reuse (licence check), Forgejo Actions (CI).

## A small starting set

chi, templ, one SQLite driver, goqu or sqlc, env, x/crypto, x/sync, uuid, testify; Turbo, Stimulus, Tailwind, esbuild.
