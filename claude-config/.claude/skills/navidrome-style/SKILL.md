---
name: "navidrome-style"
description: "Only when the person explicitly asks for the Navidrome look, style or theme for an app. Gives Navidrome's exact web look (Material 2: blue 48px top bar, 240px icon sidebar, #303030 page with #424242 surfaces, cover grids, compact tables) as a ready stylesheet, theme objects for MUI and Vuetify, its full frontend stack, and a build plan. Never use it by default."
---

# Navidrome style

The look and frontend stack of Navidrome, read from its source at version 0.66.0
(github.com/navidrome/navidrome, folder `ui/`) on 2026-12-27, plus the defaults it inherits from
Material UI 4.12.4 and react-admin 3.19.12. Use it **only when the person asks for it**.

Files here:

- `navidrome-style.css`: the look as plain CSS, light and dark, no framework. Copy it into the project.
- `example.html`: a small original app (a bookshelf) using it. Open it to see the target.

## Where the look comes from

Navidrome draws very little itself. The look is **Material Design 2** from Material UI v4, arranged by
react-admin v3, with about 30 small theme files on top. To reproduce it, get three things right: the
palette, react-admin's layout sizes, and Navidrome's few own components (cover grid, player bar, sign-in).

## The stack

| Job | Library (version in 0.66.0) |
|---|---|
| UI framework | React 17.0.2, plain JavaScript (JSX), a little TypeScript checking |
| Admin shell: layout, lists, forms, routing, auth, i18n | react-admin 3.19.12 |
| Components | @material-ui/core 4.12.4, @material-ui/lab 4.0.0-alpha.61 |
| Styling | JSS through `makeStyles` from @material-ui/core, `clsx` for joining classes |
| Icons | @material-ui/icons 4.11.3, react-icons 5 (Md, Fa, Bi, Go, Vsc and others) |
| State | redux 4.2, react-redux 7, redux-saga, connected-react-router |
| Routes | react-router-dom 5.3 with **hash history** (`/#/album/...`) |
| Forms | react-final-form (inside react-admin); JSONForms 2.5 for plugin settings |
| Data | ra-data-json-server wrapped by its own `dataProvider`; JWT read with jwt-decode |
| Live updates | server-sent events (`eventStream.js`) |
| Translations | ra-i18n-polyglot |
| Player | navidrome-music-player 4.25 (a fork of react-jinke-music-player) |
| Drag and drop, keys, sizes, pictures | react-dnd 14, react-hotkeys 2, react-measure, react-image-lightbox |
| HTML safety | dompurify |
| Build | Vite 7, @vitejs/plugin-react, vite-plugin-pwa with workbox (`injectManifest`) |
| Tests and checks | Vitest 4, Testing Library, jsdom, ESLint 8, Prettier 3 |
| Delivery | `vite build`, embedded in the Go program with `embed.go`, one file to install |

How it fits: `App.jsx` makes the store, then `<Admin>` gets a dataProvider, authProvider, i18nProvider,
layout and login page. Each thing in the app is a `<Resource>` with its own folder (list, show, edit,
icon). The menu builds itself from the resources; settings resources go into the user menu.

**For a new app do not copy these versions.** React 17, Material UI 4 and react-admin 3 are old major
versions that cannot be upgraded in place. Use the current releases (check them first) with the tokens
below, or the plain CSS here.

## Colours

| Role | Light | Dark |
|---|---|---|
| Page | `#fafafa` | `#303030` |
| Surface (cards, tables, dialogs) | `#fff` | `#424242` |
| Top bar (the theme's **secondary**) | `#3f51b5` | `#2979ff` |
| Primary (buttons, focus, links) | `#3f51b5` | `#90caf9` |
| Text on primary | `#fff` | `rgba(0,0,0,.87)` |
| Text | `rgba(0,0,0,.87)` | `#fff` |
| Second text, icons, menu | `rgba(0,0,0,.54)` | `rgba(255,255,255,.7)` |
| Disabled text | `rgba(0,0,0,.38)` | `rgba(255,255,255,.5)` |
| Divider | `rgba(0,0,0,.12)` | `rgba(255,255,255,.12)` |
| Table row line | `#e0e0e0` | `#515151` |
| Hover / selected | black at .04 / .08 | white at .08 / .16 |
| Field fill | `rgba(0,0,0,.04)` | `rgba(255,255,255,.09)` |
| Error | `#f44336` | `#f44336` |
| Tile title / subtitle | `black` / `#696969` | `#eee` / `#c5c5c5` |
| Player accent | `#5f5fc4` | `#5f5fc4`, hover `#7171d5` |

Easy to miss: react-admin paints the bar with `secondary`, not `primary`. The dark theme sets `secondary`
to Material's whole blue scale, and Material UI takes its A400 shade, which gives `#2979ff`.

The other themes in `ui/src/themes` (Spotify-like, Nord, Dracula, Gruvbox, Catppuccin, Rosé Pine, Solarized,
Tokyo Night and more) are the same layout with another palette and small overrides.

## Type

Roboto, Helvetica, Arial, sans-serif. Navidrome does not ship Roboto, so machines without it show
Helvetica or Arial. Only 400, 500 and 700.

| Use | Size, weight, line height |
|---|---|
| Bar title, section title (h6) | 20px, 500, 1.6 |
| Page heading (h5) | 24px, 400, 1.334 |
| Menu items, inputs (body1) | 16px, 400, 1.5 |
| Table cells, tile titles (body2) | 14px, 400, 1.43 |
| Table headings | 14px, 500, line 24px |
| Buttons | 14px (small 13px), 500, 1.75, UPPERCASE |
| Tile subtitles, captions | 12px, 400, 1.66 |

## Sizes, depth, motion

- Spacing unit 8px. Corner radius 4px everywhere; covers are square; only icon buttons are round.
- Breakpoints: 600, 960, 1280, 1920.
- Bar 48px (56px on phones), fixed; react-admin hides it on scroll down, Navidrome turns that off.
- Sidebar 240px, folds to a 55px icon strip; it has **no background and no border**. Under 600px it is a drawer.
- Menu items 36px tall, 16px side padding, 24px icon, text at 56px. Sub-items indent to 32px. The current
  page is **bold in the main text colour**, with no fill and no side line. Groups fold; an open group shows a down arrow in
  place of its icon.
- Content padding: 8px top, 24px right and bottom, 5px left.
- Cards use Material elevation 1, the bar elevation 4. No borders on cards.
- Motion: width changes 195ms `cubic-bezier(.4,0,.6,1)`, tile overlay 150ms ease-out, cover fade 300ms.

## Navidrome's own parts

- **Cover grid**: 2, 3, 4, 6, 9 columns by breakpoint, 20px gaps, 20px margin. Square cover, `object-fit: contain`.
  On hover a 48px strip fades in at the bottom (black .7 to .4 to 0) with play at the start and a menu at the end; on
  touch it is always shown. Below: title 14px, subtitle 12px, one line each with ellipsis. Missing items at 30% opacity.
- **Tables**: Material `size="small"`, head sticky on the surface colour, a line under every row, no zebra. The
  row menu appears on hover on desktop. Whole row clickable.
- **Detail page**: a card with the cover at the start (8em, 10em, 15em by breakpoint), then name, artist, facts, rating.
- **Toolbar**: filled inputs (label inside, line below) at the start, text buttons with icons at the end.
- **Player**: fixed bar at the bottom; page and menu get 80px bottom padding while it is open.
- **Sign-in**: 300px card, 6em from the top, 90% opaque over a full-page photo, 6.3em logo overlapping the top edge.
- **Theme choice**: saved per browser, "auto" follows the system. `body` background and `meta theme-color` are updated
  with it, so pull-to-refresh and the phone status bar match.

## My other rules still win

No tinted or filled chips (Navidrome uses chips for genres: use plain text links), no long dashes, no dot separators
(Navidrome shows dots between facts: use commas or space), real copy, and the Arabic and right-to-left rules. For Arabic use a
font with Arabic letters beside Roboto and do not uppercase. The CSS here uses logical directions, so
`dir="rtl"` flips the menu and tables.

Do not copy the name, logo, photos or the code. Navidrome is **GPL-3.0**: pasting its source into an app that is
given to others puts that app under the GPL. Colours and sizes are fine, and Material UI and react-admin are MIT.

## Plan for a new app

1. **Pick the route.** Server pages or small app: the CSS here. React app with many lists and forms: current react-admin
   with the theme below. Vue: Vuetify with the theme below.
2. **Theme first.** Put in light and dark tokens, the font, 4px radius, and the system / dark / light switch. Set the class
   in the `<head>` before anything is drawn, so the page does not flash.
3. **Shell.** Bar, folding sidebar, content padding. Check at 375, 800 and 1300px.
4. **One list page and one detail page** with real data: toolbar, table or grid, paging, empty and error states.
5. **Forms and dialogs**, then sign-in.
6. **Compare** with `example.html` side by side in both themes, and right to left if the app has Arabic.

MUI (current versions; `mode` was `type` in v4):

```js
const base = { shape: { borderRadius: 4 }, typography: { fontFamily: 'Roboto, Helvetica, Arial, sans-serif' } }
export const light = createTheme({ ...base, palette: { mode: 'light', primary: { main: '#3f51b5' }, secondary: { main: '#3f51b5' },
  background: { default: '#fafafa', paper: '#fff' } } })
export const dark = createTheme({ ...base, palette: { mode: 'dark', primary: { main: '#90caf9' }, secondary: { main: '#2979ff' },
  background: { default: '#303030', paper: '#424242' } } })
// Newer MUI lightens dark surfaces by elevation: turn it off with MuiPaper styleOverrides root backgroundImage 'none'.
// <AppBar color="secondary">, <Toolbar variant="dense">, <Table size="small">, inputs variant="filled"
```

Vuetify 3:

```js
themes: {
  light: { dark: false, colors: { background: '#fafafa', surface: '#ffffff', primary: '#3f51b5', secondary: '#3f51b5', error: '#f44336' } },
  dark: { dark: true, colors: { background: '#303030', surface: '#424242', primary: '#90caf9', secondary: '#2979ff', error: '#f44336' } },
}
// defaults: VAppBar { color: 'secondary', height: 48 }, VNavigationDrawer { width: 240, railWidth: 55, border: 0, color: 'background' },
// VTextField { variant: 'filled' }, VDataTable { density: 'compact' }, VBtn { rounded: 'sm' }
```

These two theme blocks are written from the values above and have not been run in a project yet. The CSS and
`example.html` have been checked in Chrome in light and dark.

Already done this way: `~/Code/readeck-server/look/navidrome.css` (Readeck, light and dark) and
`~/Code/miniflux-server/deploy/navidrome.css` (Miniflux, dark).
