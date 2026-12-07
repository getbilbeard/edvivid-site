# Private school sample pages

Each folder under `s/` is a private page for one school. A principal opens the link from an email and watches the sample on the page. There is no sign-in.

Do not link these pages from `index.html`, `for-schools.html`, `sample.html`, the nav, the footer, or the outreach kit.

## Folder layout

```
s/<school>-<6-char>/
  index.html    the watch page
  sample.mp4    the video
  mascot.jpg    header image and video poster
  thumb.jpg     1200x630 email image (mascot + play button)
```

`<school>` is the school name in lowercase, with spaces and punctuation turned into hyphens. `<6-char>` is an unguessable suffix, for example `lincoln-elementary-k7m2qx`.

The public URL is `https://edvivid.com/s/<school>-<6-char>/`.
The thumbnail URL is `https://edvivid.com/s/<school>-<6-char>/thumb.jpg`.
In the delivery email, use the thumbnail as the image and the page URL as the link.

## Add the next school

From the repo root, with `ffmpeg`, `ffprobe`, `python3`, and ImageMagick installed (`magick`, or `convert` and `identify`):

```bash
scripts/new-sample.sh \
  --school "Lincoln Elementary" \
  --host "Rosie" \
  --video path/to/sample.mp4 \
  --mascot path/to/mascot.jpg
```

The script prints the page URL and the thumbnail URL. It builds the folder, remuxes the video with faststart when the file is already H.264 and AAC, and otherwise re-encodes so iPhone Safari can play it. `--host` is the mascot's name. Leave it off to say "Your mascot".

Optional `--ink` and `--accent` take `#rrggbb` colors. Without them, the page uses EdVivid navy `#17264c` and coral `#fa5a43`. A custom accent also colors the play button and the bar under the video.

## Slug

The suffix is 6 characters from `a-z` and `0-9`. The script generates one with Python's `secrets` module. To make one yourself:

```bash
python3 -c 'import secrets,string; a=string.ascii_lowercase+string.digits; print("".join(secrets.choice(a) for _ in range(6)))'
```

Pass it with `--slug` only when you need a chosen suffix. Do not reuse a suffix, and do not use a word a person could guess.

## What to swap by hand

Prefer the script. To update an existing folder without it:

- Replace `sample.mp4` with an H.264, yuv420p, AAC MP4. Run `ffmpeg -i input.mp4 -c copy -movflags +faststart sample.mp4` so playback can start before the file finishes downloading.
- Replace `mascot.jpg`. The page uses it as the header image and as the video `poster`.
- Replace `thumb.jpg` with a 1200x630 JPEG of that mascot and a play button (see below).
- In `index.html`, update the school name, host name, download filename, mailto subject, and the `og:image` / `twitter:image` URLs.

Keep these attributes on the `<video>` element so it plays inline on iPhone Safari and Chrome: `controls`, `playsinline`, `webkit-playsinline`, and `poster="mascot.jpg"`.

The "Start weekly episodes" button is a `mailto:` to `jacquie@edvivid.com` with the school name in the subject. That address is set in `scripts/new-sample.sh`.

## Thumbnail

`scripts/new-sample.sh` writes `thumb.jpg` with ImageMagick: a 1200x630 canvas in the site's paper color, the mascot fitted in the middle, and a coral play button over the figure. A near-white studio background is lifted off the mascot so the character sits on the canvas. Other backgrounds are left as they are.

## Keep the pages unlisted

- Every sample page includes `<meta name="robots" content="noindex,nofollow">`. Leave that tag in the template.
- `robots.txt` contains `Disallow: /s/` (with the trailing slash, so `/sample.html` and `/sitemap.xml` stay allowed). Do not remove it.
- Do not add any `/s/` URL to `sitemap.xml`.
