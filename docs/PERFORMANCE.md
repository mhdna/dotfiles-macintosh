# Performance

## Known slow spots

- lf: code and text go through bat, about 30 ms a file. Preloading hides most of it.

## 2027-01-01: zsh starts in about 0.1 s

**Symptom:** a new shell was slow to open.
**Finding:** a login shell took 0.75 to 0.9 s on a fairly quiet machine and several seconds on a busy one; zsh with no config takes 8 ms. `.zprofile` ran twice. Each start ran brew three times or more, plus gdircolors, gfind, java_home, sudo, atuin and zoxide. PATH was rebuilt one folder at a time from 400+ `opt/*/bin` folders and grew in nested shells (1359 entries seen). The completion check took about 50 ms.
**Change:** `.zprofile` runs once. The slow answers are kept in `~/.cache/zsh/startup-*.zsh`, written by `zsh/.config/zsh/startup-cache.zsh` again when Homebrew, Java, `~/bin`, `.dircolors` or `.zprofile` changes. PATH lists each folder once and only the `opt` folders that change which program runs (81 entries). The completion check runs only when a completion folder changed. Linux-only lines are skipped on a Mac. Old against new, side by side on a busy machine: 1.05 to 3.5 s against 0.07 to 0.17 s. All 4635 commands, the aliases, keys, completions and environment came out the same as before.
**Not done:** atuin still makes its session id at each start, and wakatime still runs at every prompt.

## 2026-12-30: lf previews in about 7 ms once made

**Symptom:** previews had to be very fast while moving through a folder.
**Finding:** starting helper programs was most of the cost: `file` 38 ms, `kitten icat` 34 ms before doing any work (165 ms with a 2.4 MB screenshot), bash 20 ms, plus 100 ms for a video thumbnail, all repeated on every visit.
**Change:** one native program, `lf/.config/lf/lfpreview.m`, does images, videos, PDFs and documents. It keeps thumbnails in `~/.cache/lf/thumbs` (150 MB at most, none when the disk has under 300 MB free) and kitty reads them from there itself. `set preload true` makes nearby previews in advance. Measured for the preview program alone, first time then again: 2.4 MB png 54 then 7 ms, 8 MB jpg 122 then 7 ms, 234 MB mov 165 then 6 ms, 106 MB webm 126 then 7 ms. In lf, from key press to picture: 22 to 62 ms.
**Not done:** a highlighter of our own in place of bat; a preview server that stays running (starting the program costs about 4 ms).
