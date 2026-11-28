# Fixed bugs

## 2026-11-28: opt+w, opt+t and other app shortcuts often did nothing

**Symptom:** the focus-or-launch hotkeys (opt+w Brave, opt+t Kitty, opt+a, opt+c, opt+r, opt+p, opt+v...) often failed to bring the app forward; the other hotkeys worked.
**Cause:** they used `hs.application.launchOrFocusByBundleID` and `app:activate()`. Since macOS 14 an app may ignore an activate request from a background app like Hammerspoon, so the request was silently dropped. launchOrFocus also blocks Hammerspoon while a slow app starts. (Inferred from the setup; not reproduced from a log.)
**Fix:** new `hammerspoon/.hammerspoon/focus_app.lua` focuses one of the app's windows through Accessibility and falls back to `open -b` (a Dock click) if the app still isn't frontmost after 150 ms; used by `app_switcher.lua`, `toggle_apps.lua` and `init.lua`. No automated test.

## 2026-11-05 — opt+` (Mission Control) and cmd+` did nothing

**Symptom:** opt+` stopped opening Mission Control.
**Cause:** the hotkeys were bound by the name "`", which Hammerspoon resolves through the keyboard layout active at load; with Arabic selected it did not match the backtick key. (Inferred from the setup; not reproduced.)
**Fix:** bound by raw keycode 50 in `hammerspoon/.hammerspoon/init.lua`, including the § to ` remap. No automated test.

Newest first.

## 2026-10-30: Moji's emojis never appeared in Alacritty

**Symptom:** picking emojis in Moji (ctrl+cmd+space) and pressing ctrl+c closed the picker,
but nothing was typed into the terminal.

**Cause:** `hammerspoon/.hammerspoon/moji.lua` typed the emojis with `hs.eventtap.keyStrokes`,
i.e. synthetic key events carrying a Unicode string. Alacritty drops those for non-ASCII text.

**Fix:** `moji.lua` now pastes instead: it saves the clipboard, sets the emojis (marked
`org.nspasteboard.TransientType` so clipboard managers skip them), sends cmd+v and puts the old
clipboard back half a second later. No automated tests; checked by hand in Alacritty.
