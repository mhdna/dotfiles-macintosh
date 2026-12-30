# Performance

## Known slow spots

- lf: code and text go through bat, about 30 ms a file. Preloading hides most of it.

## 2026-12-30: lf previews in about 7 ms once made

**Symptom:** previews had to be very fast while moving through a folder.
**Finding:** starting helper programs was most of the cost: `file` 38 ms, `kitten icat` 34 ms before doing any work (165 ms with a 2.4 MB screenshot), bash 20 ms, plus 100 ms for a video thumbnail, all repeated on every visit.
**Change:** one native program, `lf/.config/lf/lfpreview.m`, does images, videos, PDFs and documents. It keeps thumbnails in `~/.cache/lf/thumbs` (150 MB at most, none when the disk has under 300 MB free) and kitty reads them from there itself. `set preload true` makes nearby previews in advance. Measured for the preview program alone, first time then again: 2.4 MB png 54 then 7 ms, 8 MB jpg 122 then 7 ms, 234 MB mov 165 then 6 ms, 106 MB webm 126 then 7 ms. In lf, from key press to picture: 22 to 62 ms.
**Not done:** a highlighter of our own in place of bat; a preview server that stays running (starting the program costs about 4 ms).
