# Fixed bugs

## 2026-12-30: lf showed no image, video or PDF previews

**Symptom:** selecting a picture, video, PDF or document in lf left the preview pane empty. Markdown could hang.
**Cause:** `kitty_display_image` in `lf/.config/lf/preview` began with `exit 1` (since 2026-10-22), so it quit before drawing. Inside tmux, kitty's "delete all images" also skips the kind of image tmux needs, so old pictures would have stayed behind text. `glow` waited on the terminal lf was using.
**Fix:** `lfpreview.m` draws them now (`preview` builds and runs it), `cleaner` deletes by image id range, and markdown goes to bat. `preview-more` lists archives, audio, databases, programs and unknown files. Checked by running lf in and out of tmux against kitty's own terminal engine offscreen: one picture on every picture file, none left on text. No automated test.

## 2026-12-30: nvim stayed dark when macOS switched to light mode

**Symptom:** kitty and tmux followed the system's light/dark switch, nvim kept its dark theme.
**Cause:** `M.Dark()` in `nvim/.config/nvim/lua/core/colorscheme.lua` ran `set bg=dark`. Nvim follows the terminal's background by itself, but stops once 'background' is set by hand.
**Fix:** the new `M.Auto()` loads gruvbox without setting 'background', and a `ColorScheme` autocommand clears gruvbox's own background after each reload. Checked in a separate tmux server by switching its theme files dark, light, dark with nvim open. No automated test.

## 2026-12-18: lf opened images in nsxiv instead of the default app

**Symptom:** pressing l or the right arrow on an image in lf started nsxiv in XQuartz, not the app macOS opens images with.
**Cause:** the `image/*` case of `cmd open` in `lf/.config/lf/lfrc` was written to run `nsxiv-wrapper` on the whole folder.
**Fix:** that case now runs `open` on the selected images. Checked in a separate lf with a stand-in `open`: one image, several at once, and names with spaces and brackets. No automated test.

## 2026-11-30: mpv opened the gallery instead of playing the next video

**Symptom:** when a video ended, mpv paused on the playlist gallery instead of playing the next file in the folder; next/prev still worked by hand.
**Cause:** `start_on_file_end=yes` in the playlist-view script opts. Its `eof-reached` watcher opens the gallery (and pauses) at the end of every file whenever the playlist has more than one entry, which is always true with `autocreate-playlist=filter`.
**Fix:** set `start_on_file_end=no` in `mpv/.config/mpv/script-opts/playlist_view.conf`. The gallery still opens with g or Enter. No automated test.

## 2026-11-28: opt+ hotkeys (opt+w, opt+t...) did nothing

**Symptom:** every hotkey with only Option (or Option+Shift) did nothing and typed its character instead (opt+t gave †); ctrl+cmd and cmd hotkeys still worked.
**Cause:** Secure Input was stuck on, held by loginwindow (`ioreg -l -w 0 | grep SecureInput` showed its pid). While it's on, macOS withholds keystrokes from other apps, and Option-only hotkeys are among the ones it holds back. An event-tap workaround was tried and reverted: taps see nothing under Secure Input either. Not a config bug.
**Fix:** lock the screen (ctrl+cmd+q) and log back in, which releases it. On the config side, `hammerspoon/.hammerspoon/focus_app.lua` (focus a window, fall back to `open -b`) was added while chasing this; it stays because it no longer blocks Hammerspoon while a slow app launches.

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
