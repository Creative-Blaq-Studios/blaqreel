#!/bin/sh
# check-machine.sh: what BlaqReel needs that this machine does not have yet,
# what it takes to get it, and how long, before anything is installed.
#
# Runs with what every Mac and Linux machine already has (sh, curl, df,
# uname), so it works before Flutter, Dart or git are installed. It never
# calls git (on a bare Mac that opens Apple's installer) and installs
# nothing: it prints the plan, and the person says yes before any of it runs.
#
#   sh check-machine.sh            the check, with a 4 MB speed test
#   sh check-machine.sh --offline  no speed test: times at 10 and 100 Mbit/s
#   sh check-machine.sh --speed 50 times at 50 Mbit/s, no speed test
#
# Exits 0 when everything required is here, 2 when something is missing.
#
# Sizes in MB, measured against each installer; keep them in step with
# setupSizes in blaq_reel/lib/cli/setup_check.dart (a test compares them).
# Minutes are installing (or a first run) after the download, as timed on
# a Mac; a busy machine takes longer.

set -u

FLUTTER_VERSION=3.47.2
CLT_DL=852 CLT_DISK=1870 CLT_MIN=6
BREW_DL=150 BREW_DISK=330 BREW_MIN=2
FLUTTER_DL=2260 FLUTTER_DISK=3900 FLUTTER_MIN=3
FLUTTER_LINUX_DL=1574
FFMPEG_BREW_DL=47 FFMPEG_BREW_DISK=152 FFMPEG_MIN=1
FFMPEG_APT_DL=162 FFMPEG_APT_DISK=546
FONTS_APT_DL=3 FONTS_APT_DISK=7
BASE_APT_DL=15 BASE_APT_DISK=60
CHROME_DL=291 CHROME_DISK=1500 CHROME_MIN=1

speed=""
measure=1
while [ $# -gt 0 ]; do
  case "$1" in
    --offline) measure=0 ;;
    --speed) shift; speed="${1:-}"; measure=0 ;;
    -h|--help) sed -n '2,20p' "$0"; exit 0 ;;
    *) echo "check-machine.sh: unknown option $1" >&2; exit 64 ;;
  esac
  shift
done

os=$(uname -s)
arch=$(uname -m)
case "$os" in
  Darwin) mac=1; osname="macOS $(sw_vers -productVersion 2>/dev/null)"; cores=$(sysctl -n hw.ncpu 2>/dev/null) ;;
  Linux) mac=0; osname="Linux"; [ -r /etc/os-release ] && osname=$(. /etc/os-release && echo "${PRETTY_NAME:-Linux}"); cores=$(nproc 2>/dev/null) ;;
  *) echo "This is $os. BlaqReel films render on a Mac or on Linux; on Windows only the older JSON reels work. See INSTALL.md step 1."; exit 2 ;;
esac
free=$(df -Pk "$HOME" 2>/dev/null | awk 'NR==2 { print int($4 / 1024) }')

if [ "$mac" = 1 ]; then
  flutter_url="https://storage.googleapis.com/flutter_infra_release/releases/stable/macos/flutter_macos_$( [ "$arch" = arm64 ] && echo arm64_ )${FLUTTER_VERSION}-stable.zip"
else
  flutter_url="https://storage.googleapis.com/flutter_infra_release/releases/stable/linux/flutter_linux_${FLUTTER_VERSION}-stable.tar.xz"
  FLUTTER_DL=$FLUTTER_LINUX_DL
fi

# The speed: the first 4 MB of the Flutter archive this machine would
# fetch, from Flutter's own storage. Nothing else leaves the machine.
if [ "$measure" = 1 ] && command -v curl >/dev/null 2>&1; then
  speed=$(curl -s -o /dev/null -r 0-4194303 --max-time 15 -w '%{size_download} %{time_total}' "$flutter_url" 2>/dev/null |
    awk '$1 >= 1048576 && $2 > 0 { printf "%.0f", $1 * 8 / $2 / 1000000 }')
fi

# What is here.
have() { command -v "$1" >/dev/null 2>&1; }
clt=0; git_ok=0; brew=0; flutter=""; flutter_ok=0; ffmpeg=0; chrome=0; font=1
if [ "$mac" = 1 ]; then
  if dev=$(xcode-select -p 2>/dev/null) && [ -x "$dev/usr/bin/git" ]; then clt=1; git_ok=1; fi
  if have brew || [ -x /opt/homebrew/bin/brew ] || [ -x /usr/local/bin/brew ]; then brew=1; fi
  for app in "/Applications/Google Chrome.app" "$HOME/Applications/Google Chrome.app" "/Applications/Chromium.app"; do
    [ -d "$app" ] && chrome=1
  done
else
  clt=1
  base=""
  for c in google-chrome google-chrome-stable chromium chromium-browser; do have "$c" && chrome=1; done
  # Any font file where Linux keeps them, as setup's check looks.
  font=0
  for d in /usr/share/fonts /usr/local/share/fonts "$HOME/.fonts" "$HOME/.local/share/fonts"; do
    [ -d "$d" ] && find "$d" -type f \( -name '*.ttf' -o -name '*.otf' -o -name '*.ttc' \) 2>/dev/null | grep -q . && font=1
  done
fi
if have flutter; then
  flutter=$(flutter --version 2>/dev/null | awk '/^Flutter / { print $2; exit }')
  case "$flutter" in
    3.4[7-9]*|3.[5-9][0-9]*|[4-9].*) flutter_ok=1 ;;
  esac
fi
if have ffmpeg && ffmpeg -hide_banner -encoders 2>/dev/null | grep -q libx264; then ffmpeg=1; fi

# The plan: each missing item as "name|download|disk|minutes|why|command".
plan=""
add() { plan="$plan$1|$2|$3|$4|$5|$6
"; }
if [ "$mac" = 1 ]; then
  [ "$clt" = 1 ] || add "Apple's command line tools" $CLT_DL $CLT_DISK $CLT_MIN \
    "git, and clang for packages with native code; Homebrew needs them" \
    "xcode-select --install   (opens Apple's installer window: the person clicks Install)"
  [ "$brew" = 1 ] || [ "$ffmpeg" = 1 ] || add "Homebrew" $BREW_DL $BREW_DISK $BREW_MIN \
    "installs FFmpeg" \
    '/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"   (asks for the password: the person runs it in a terminal)'
  [ "$flutter_ok" = 1 ] || add "Flutter $FLUTTER_VERSION" $FLUTTER_DL $FLUTTER_DISK $FLUTTER_MIN \
    "the app, the build and BlaqReel's command line (Dart comes with it)" \
    "mkdir -p \"\$HOME/development\" && curl -fL -o \"\$HOME/development/flutter.zip\" $flutter_url && unzip -q \"\$HOME/development/flutter.zip\" -d \"\$HOME/development\" && rm \"\$HOME/development/flutter.zip\" && echo 'export PATH=\"\$HOME/development/flutter/bin:\$PATH\"' >> \"\$HOME/.zprofile\""
  [ "$ffmpeg" = 1 ] || add "FFmpeg with libx264" $FFMPEG_BREW_DL $FFMPEG_BREW_DISK $FFMPEG_MIN \
    "encodes the film and mixes its sound" "brew install ffmpeg"
else
  base=""
  for t in git curl unzip xz zip; do have "$t" || base="$base $t"; done
  [ -z "$base" ] || add "git, curl, unzip, xz and zip" $BASE_APT_DL $BASE_APT_DISK 1 \
    "fetching BlaqReel and unpacking Flutter (missing:$base)" \
    "sudo apt-get install -y git curl unzip xz-utils zip   (asks for the password)"
  [ "$flutter_ok" = 1 ] || add "Flutter $FLUTTER_VERSION" $FLUTTER_DL $FLUTTER_DISK $FLUTTER_MIN \
    "the app, the build and BlaqReel's command line (Dart comes with it)" \
    "mkdir -p \"\$HOME/development\" && curl -fL $flutter_url | tar -xJ -C \"\$HOME/development\" && echo 'export PATH=\"\$HOME/development/flutter/bin:\$PATH\"' >> \"\$HOME/.profile\""
  [ "$ffmpeg" = 1 ] || add "FFmpeg with libx264" $FFMPEG_APT_DL $FFMPEG_APT_DISK $FFMPEG_MIN \
    "encodes the film and mixes its sound" "sudo apt-get install -y ffmpeg   (asks for the password)"
  [ "$font" = 1 ] || add "A font (Roboto)" $FONTS_APT_DL $FONTS_APT_DISK 1 \
    "text the app does not bundle" "sudo apt-get install -y fonts-roboto   (asks for the password)"
fi

# Minutes to fetch MB at the speed (or at $2 Mbit/s), never under one.
mins() { awk -v mb="$1" -v s="$2" 'BEGIN { m = mb * 8 / s / 60; printf "%d", (m < 1 ? 1 : m + 0.999) }'; }
size() { awk -v mb="$1" 'BEGIN { if (mb >= 1000) printf "%.1f GB", mb / 1000; else printf "%d MB", mb }'; }
at() {
  if [ -n "$speed" ]; then echo "about $(mins "$1" "$speed") min"
  elif [ "$(mins "$1" 100)" = "$(mins "$1" 10)" ]; then echo "about $(mins "$1" 10) min"
  else echo "$(mins "$1" 100) to $(mins "$1" 10) min"; fi
}

echo "BlaqReel: what this machine needs first"
echo "  $osname on $arch, ${cores:-?} cores, $(size "${free:-0}") free in your home folder"
if [ -n "$speed" ]; then
  if [ "$measure" = 0 ]; then echo "  Speed: $speed Mbit/s (as given)"
  else echo "  Speed: $speed Mbit/s (measured just now: 4 MB from Flutter's own storage)"; fi
else
  why=""
  [ "$measure" = 1 ] && { have curl && why=" (Flutter's storage did not answer in 15 s)" || why=" (no curl here yet)"; }
  echo "  Speed: not measured$why; times below are at 100 to 10 Mbit/s"
fi
[ "$mac" = 1 ] && [ "$arch" != arm64 ] && echo "  An Intel Mac: films draw, more slowly than on Apple silicon."
echo
mark() { [ "$1" = 1 ] && echo "✓" || echo "✗"; }
echo "Here"
if [ "$mac" = 1 ]; then
  echo "  $(mark $clt) Apple's command line tools (git, clang)"
  echo "  $(mark $brew) Homebrew$( [ "$brew" = 0 ] && [ "$ffmpeg" = 1 ] && echo ' (not needed: FFmpeg is here)')"
else
  echo "  $( [ -z "$base" ] && echo ✓ || echo ✗) git, curl, unzip, xz and zip"
  echo "  $(mark $font) a font for text the app does not bundle"
fi
echo "  $(mark $flutter_ok) Flutter 3.47 or newer$( [ -n "$flutter" ] && echo " (found $flutter)")"
echo "  $(mark $ffmpeg) FFmpeg with libx264"
echo "  $( [ "$chrome" = 1 ] && echo "✓" || echo "○") Chrome (optional: draws the film on the GPU in the browser lane; without it, Flutter's own runner draws it)"
echo

if [ -z "$plan" ]; then
  echo "Nothing to install: everything a film needs first is here. Go on with INSTALL.md."
  exit 0
fi

echo "To install, in this order"
n=0; dl=0; disk=0; inst=0
printf '%s' "$plan" | {
  while IFS='|' read -r name d k m why cmd; do
    n=$((n + 1))
    echo "  $n. $name: $(size "$d") download, $(size "$k") on disk; $(at "$d") to download, about $m min to install"
    echo "     $why"
    echo "     $cmd"
  done
}
dl=$(printf '%s' "$plan" | awk -F'|' '{ s += $2 } END { print s + 0 }')
disk=$(printf '%s' "$plan" | awk -F'|' '{ s += $3 } END { print s + 0 }')
inst=$(printf '%s' "$plan" | awk -F'|' '{ s += $4 } END { print s + 0 }')
echo
if [ -n "$speed" ]; then
  total="about $(( $(mins "$dl" "$speed") + inst )) minutes in all ($(mins "$dl" "$speed") downloading at $speed Mbit/s, $inst installing)"
else
  total="$(( $(mins "$dl" 100) + inst )) to $(( $(mins "$dl" 10) + inst )) minutes in all, at 100 to 10 Mbit/s"
fi
echo "In all: $(size "$dl") to download, $(size "$disk") on disk: $total."
if [ -n "$free" ] && [ "$free" -lt "$disk" ]; then
  echo "  ✗ Only $(size "$free") free: clear some space first."
fi
[ "$chrome" = 0 ] && echo "Optional: Chrome, $(size $CHROME_DL) download, $(size $CHROME_DISK) on disk, $(at $CHROME_DL): google.com/chrome$( [ "$mac" = 1 ] && echo ', or brew install --cask google-chrome')."
echo "Nothing has been installed. Ask the person before running any of it."
exit 2
