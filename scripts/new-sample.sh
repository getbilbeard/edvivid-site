#!/usr/bin/env bash
# Create an unlisted EdVivid sample page from a school name, video, and mascot image.
# Usage: scripts/new-sample.sh --school "Warcraft" --host "Roy" --video sample.mp4 --mascot roy.jpg
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TEMPLATE="$ROOT/scripts/sample-page.template.html"
DEST_ROOT="$ROOT/s"
BASE_URL="https://edvivid.com"
CONTACT_EMAIL="jacquie@edvivid.com"

school=""
host="Your mascot"
video=""
mascot=""
slug=""
force=0
ink="#17264c"
accent="#fa5a43"
shadow=""

usage() {
  cat <<'EOF'
Usage: scripts/new-sample.sh --school NAME --video FILE --mascot FILE [options]

Options:
  --host NAME     Mascot's name. Default: "Your mascot"
  --slug ABC123   Exact 6-character suffix (a-z, 0-9). Default: random
  --ink HEX       Dark color, #rrggbb. Default: #17264c
  --accent HEX    Button and label color, #rrggbb. Default: #fa5a43
  --force         Replace an existing folder for this school and slug

Creates s/<school>-<6-char>/ with:
  index.html   watch page (noindex)
  sample.mp4   video, remuxed with faststart for phone playback
  mascot.jpg   poster and header image
  thumb.jpg    1200x630 email image with a play button

Requires python3, ffmpeg, ffprobe, and ImageMagick (magick, or convert + identify).
EOF
}

die() {
  echo "error: $*" >&2
  exit 1
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --school) school="${2:-}"; shift 2 ;;
    --host) host="${2:-}"; shift 2 ;;
    --video) video="${2:-}"; shift 2 ;;
    --mascot) mascot="${2:-}"; shift 2 ;;
    --slug) slug="${2:-}"; shift 2 ;;
    --ink) ink="${2:-}"; shift 2 ;;
    --accent) accent="${2:-}"; shift 2 ;;
    --force) force=1; shift ;;
    -h|--help) usage; exit 0 ;;
    *) die "Unknown argument: $1" ;;
  esac
done

[[ -n "$school" ]] || die "Pass --school \"School Name\""
[[ -n "$host" ]] || die "Pass --host, or leave it off to use \"Your mascot\""
[[ -f "$video" ]] || die "Video not found: $video"
[[ -f "$mascot" ]] || die "Mascot image not found: $mascot"
[[ -f "$TEMPLATE" ]] || die "Missing template: $TEMPLATE"
command -v python3 >/dev/null 2>&1 || die "python3 is required"
command -v ffmpeg >/dev/null 2>&1 || die "ffmpeg is required"
command -v ffprobe >/dev/null 2>&1 || die "ffprobe is required"

if command -v magick >/dev/null 2>&1; then
  IM_CONVERT=(magick)
  IM_IDENTIFY=(magick identify)
elif command -v convert >/dev/null 2>&1 && command -v identify >/dev/null 2>&1; then
  IM_CONVERT=(convert)
  IM_IDENTIFY=(identify)
else
  die "ImageMagick is required (magick, or convert and identify)"
fi

slugify() {
  printf '%s' "$1" | tr '[:upper:]' '[:lower:]' | sed -E 's/[^a-z0-9]+/-/g; s/^-+//; s/-+$//; s/-+/-/g' | cut -c1-48
}

school_slug="$(slugify "$school")"
[[ -n "$school_slug" ]] || die "School name needs at least one letter or number"

if [[ -z "$slug" ]]; then
  slug="$(python3 -c 'import secrets,string; a=string.ascii_lowercase+string.digits; print("".join(secrets.choice(a) for _ in range(6)))')"
fi
[[ "$slug" =~ ^[a-z0-9]{6}$ ]] || die "Slug must be exactly 6 characters, a-z and 0-9"
[[ "$ink" =~ ^#[0-9a-fA-F]{6}$ ]] || die "Ink color must look like #041e43"
[[ "$accent" =~ ^#[0-9a-fA-F]{6}$ ]] || die "Accent color must look like #a42035"
if [[ -z "$shadow" ]]; then
  if [[ "${accent,,}" == "#fa5a43" ]]; then
    shadow="#f5c735"
  else
    shadow="$accent"
  fi
fi

folder="${school_slug}-${slug}"
final="$DEST_ROOT/$folder"
if [[ -e "$final" && "$force" -ne 1 ]]; then
  die "Folder already exists: s/$folder (pass --force to replace it)"
fi

if [[ -f "$ROOT/robots.txt" ]] && ! grep -q 'Disallow: /s/' "$ROOT/robots.txt"; then
  echo "warning: robots.txt is missing Disallow: /s/" >&2
fi
if [[ -f "$ROOT/sitemap.xml" ]] && grep -Eq '<loc>[^<]*/s/' "$ROOT/sitemap.xml"; then
  echo "warning: sitemap.xml lists a /s/ URL. Sample pages must stay out of the sitemap." >&2
fi

stage="$(mktemp -d)"
trap 'rm -rf "$stage"' EXIT

vcodec="$(ffprobe -v error -select_streams v:0 -show_entries stream=codec_name -of csv=p=0 "$video")"
pixfmt="$(ffprobe -v error -select_streams v:0 -show_entries stream=pix_fmt -of csv=p=0 "$video")"
acodec="$(ffprobe -v error -select_streams a:0 -show_entries stream=codec_name -of csv=p=0 "$video" || true)"

if [[ "$vcodec" == "h264" && "$pixfmt" == "yuv420p" && ( -z "$acodec" || "$acodec" == "aac" ) ]]; then
  ffmpeg -y -hide_banner -loglevel error -i "$video" -map 0:v:0 -map '0:a:0?' -c copy -movflags +faststart "$stage/sample.mp4"
else
  echo "Re-encoding for iPhone playback (H.264 + AAC)..." >&2
  ffmpeg -y -hide_banner -loglevel error -i "$video" -map 0:v:0 -map '0:a:0?' \
    -c:v libx264 -pix_fmt yuv420p -profile:v high -level 4.0 -movflags +faststart \
    -c:a aac -b:a 160k -ac 2 \
    "$stage/sample.mp4"
fi

"${IM_CONVERT[@]}" "$mascot" -auto-orient -resize '1600x1600>' -strip -quality 90 "$stage/mascot.jpg"

read -r mw mh < <("${IM_IDENTIFY[@]}" -format '%w %h\n' "$stage/mascot.jpg")
cut_src="$stage/mascot.jpg"

near_white_corners() {
  local file="$1" w="$2" h="$3" point x y rgb minc
  local points=("1,1" "$((w - 2)),1" "1,$((h - 2))" "$((w - 2)),$((h - 2))")
  for point in "${points[@]}"; do
    x="${point%,*}"
    y="${point#*,}"
    rgb="$("${IM_IDENTIFY[@]}" -format "%[fx:int(255*p{${x},${y}}.r)] %[fx:int(255*p{${x},${y}}.g)] %[fx:int(255*p{${x},${y}}.b)]" "$file")"
    minc="$(python3 -c 'import sys; print(min(int(c) for c in sys.argv[1].split()))' "$rgb")"
    if [[ "$minc" -lt 245 ]]; then
      return 1
    fi
  done
}

if near_white_corners "$stage/mascot.jpg" "$mw" "$mh"; then
  "${IM_CONVERT[@]}" "$stage/mascot.jpg" -alpha set -fuzz 8% \
    -fill none -draw "color 1,1 floodfill" \
    -fill none -draw "color $((mw - 2)),1 floodfill" \
    -fill none -draw "color 1,$((mh - 2)) floodfill" \
    -fill none -draw "color $((mw - 2)),$((mh - 2)) floodfill" \
    "$stage/cut.png"
  cut_src="$stage/cut.png"
fi

"${IM_CONVERT[@]}" -size 300x300 xc:none \
  -fill "$ink" -draw 'circle 150,150 150,12' \
  -fill '#ffffff' -draw 'circle 150,150 150,28' \
  -fill "$accent" -draw 'polygon 128,96 128,204 214,150' \
  "$stage/play.png"

"${IM_CONVERT[@]}" -size 1200x630 'xc:#fffaf2' \
  \( "$cut_src" -resize 'x600' \) -gravity center -geometry +0+8 -composite \
  "$stage/play.png" -gravity center -geometry +0+64 -composite \
  -strip -quality 86 "$stage/thumb.jpg"

read -r tw th < <("${IM_IDENTIFY[@]}" -format '%w %h\n' "$stage/thumb.jpg")
[[ "$tw" == "1200" && "$th" == "630" ]] || die "Thumbnail came out ${tw}x${th}, expected 1200x630"

rm -f "$stage/cut.png" "$stage/play.png"

SCHOOL_NAME="$school" \
HOST_NAME="$host" \
VIDEO_PATH="$video" \
TEMPLATE_PATH="$TEMPLATE" \
OUT_HTML="$stage/index.html" \
PAGE_URL="${BASE_URL}/s/${folder}/" \
THUMB_URL="${BASE_URL}/s/${folder}/thumb.jpg" \
CONTACT_EMAIL="$CONTACT_EMAIL" \
INK_COLOR="$ink" \
ACCENT_COLOR="$accent" \
SHADOW_COLOR="$shadow" \
python3 - <<'PY'
import html, os, re, subprocess, urllib.parse
from pathlib import Path

school = os.environ["SCHOOL_NAME"]
host = os.environ["HOST_NAME"]
page_url = os.environ["PAGE_URL"]
thumb_url = os.environ["THUMB_URL"]
email = os.environ["CONTACT_EMAIL"]

safe = re.sub(r"[^A-Za-z0-9]+", "-", school).strip("-") or "school"
download = f"{safe}-morning-news-sample.mp4"

seconds = None
probe = subprocess.run(
    ["ffprobe", "-v", "error", "-show_entries", "format=duration", "-of", "csv=p=0", os.environ["VIDEO_PATH"]],
    text=True,
    capture_output=True,
)
if probe.returncode == 0 and probe.stdout.strip():
    try:
        seconds = int(round(float(probe.stdout.strip())))
    except ValueError:
        seconds = None

if seconds is None:
    duration_html = ""
elif seconds < 90:
    duration_html = f'<p class="meta">About {seconds} seconds.</p>'
else:
    minutes = max(1, int(round(seconds / 60)))
    unit = "minute" if minutes == 1 else "minutes"
    duration_html = f'<p class="meta">About {minutes} {unit}.</p>'

subject = f"Start weekly episodes for {school}"
body = (
    f"Hi Jacquie,\n\n"
    f"We watched the {school} morning-news sample and want to start weekly episodes.\n"
)
mailto = "mailto:" + email + "?subject=" + urllib.parse.quote(subject) + "&body=" + urllib.parse.quote(body)

year = subprocess.check_output(["date", "+%Y"], text=True).strip()
school_html = html.escape(school, quote=True)
host_html = html.escape(host, quote=True)

mapping = {
    "__SCHOOL_NAME__": school_html,
    "__HOST_NAME__": host_html,
    "__DOWNLOAD_NAME__": html.escape(download, quote=True),
    "__MAILTO__": html.escape(mailto, quote=True),
    "__PAGE_URL__": html.escape(page_url, quote=True),
    "__THUMB_URL__": html.escape(thumb_url, quote=True),
    "__DURATION_HTML__": duration_html,
    "__YEAR__": html.escape(year, quote=True),
    "__INK__": html.escape(os.environ["INK_COLOR"], quote=True),
    "__ACCENT__": html.escape(os.environ["ACCENT_COLOR"], quote=True),
    "__SHADOW__": html.escape(os.environ["SHADOW_COLOR"], quote=True),
}

text = Path(os.environ["TEMPLATE_PATH"]).read_text()
for key, value in mapping.items():
    text = text.replace(key, value)
leftover = sorted(set(re.findall(r"__[A-Z0-9_]+__", text)))
if leftover:
    raise SystemExit("Unreplaced placeholders: " + ", ".join(leftover))
Path(os.environ["OUT_HTML"]).write_text(text)
PY

mkdir -p "$DEST_ROOT"
if [[ -e "$final" ]]; then
  rm -rf "$final"
fi
rm -rf "$stage/cut.png" "$stage/play.png" 2>/dev/null || true
mv "$stage" "$final"
trap - EXIT

echo "Folder: s/$folder"
echo "Page: ${BASE_URL}/s/${folder}/"
echo "Thumbnail: ${BASE_URL}/s/${folder}/thumb.jpg"
echo "Do not link this page from the public site, nav, sitemap, or outreach kit."
