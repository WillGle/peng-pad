#!/usr/bin/env bash
# Reader/browser tuning for Omarchy A on an iPad Air 1 / mini 2 (1 GB RAM).
# Run ON THE IPAD as root, e.g.:
#   orchard push scripts/hardware/reader-setup.sh /tmp/reader-setup.sh
#   orchard exec -- sudo -S sh /tmp/reader-setup.sh
# Omarchy A already ships Firefox 161 and Folio (touch EPUB reader); this adds
# zram, fonts, a PDF reader, a touch-friendly start page and conservative prefs.
set -euo pipefail
[[ $(id -u) -eq 0 ]] || { echo "run as root (sudo)" >&2; exit 1; }

TABLET=${TABLET_USER:-tablet}
HOME_DIR=$(getent passwd "$TABLET" | cut -d: -f6)
[[ -n "$HOME_DIR" && -d "$HOME_DIR" ]] || { echo "no $TABLET home" >&2; exit 1; }

say() { printf '\n== %s ==\n' "$*"; }

say "packages"
PKGS=(
  zathura zathura-pdf-mupdf
  noto-fonts noto-fonts-emoji
  ttf-dejavu ttf-liberation
  wlsunset zram-generator
  xdg-utils
)
for p in "${PKGS[@]}"; do
  if pacman -Si "$p" >/dev/null 2>&1; then
    pacman -S --needed --noconfirm "$p" || echo "WARN: $p failed" >&2
  else
    echo "skip (not in repo): $p"
  fi
done

say "zram (1 GB machine)"
cat > /etc/systemd/zram-generator.conf <<'EOF'
[zram0]
zram-size = min(ram / 2, 1024)
compression-algorithm = zstd
EOF
cat > /etc/sysctl.d/99-reader.conf <<'EOF'
vm.swappiness = 100
vm.vfs_cache_pressure = 50
vm.dirty_writeback_centisecs = 1500
EOF
sysctl --system >/dev/null 2>&1 || true
systemctl daemon-reload
systemctl start systemd-zram-setup@zram0.service 2>/dev/null || true

say "reader start page"
install -d -o "$TABLET" -g "$TABLET" "$HOME_DIR/reader-home"
cat > "$HOME_DIR/reader-home/index.html" <<'EOF'
<!doctype html>
<html lang="en"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>Reader</title>
<style>
  :root { color-scheme: dark; }
  * { box-sizing: border-box; }
  body { margin: 0; background: #17130f; color: #e8ddcf;
         font: 20px/1.5 system-ui, sans-serif; }
  main { max-width: 1100px; margin: 0 auto; padding: 6vh 4vw; }
  h1 { font-size: 2.2rem; margin: 0 0 .2em; font-weight: 600; }
  p.sub { color: #b7a894; margin: 0 0 1.4em; }
  .grid { display: grid; grid-template-columns: repeat(auto-fit,minmax(260px,1fr)); gap: 18px; }
  a.card { display: block; padding: 22px 24px; border-radius: 18px;
           background: #241d17; color: inherit; text-decoration: none;
           border: 1px solid #3a2e24; min-height: 116px; }
  a.card:active { background: #33281e; }
  a.card b { display: block; font-size: 1.25rem; margin-bottom: 4px; }
  a.card span { color: #b7a894; font-size: .95rem; }
  form { display: flex; gap: 10px; margin: 28px 0 0; }
  input { flex: 1; padding: 16px 18px; font: inherit; border-radius: 14px;
          border: 1px solid #3a2e24; background: #241d17; color: inherit; }
  button { padding: 16px 22px; font: inherit; border-radius: 14px;
           border: 0; background: #c9824a; color: #17130f; font-weight: 700; }
</style></head><body><main>
  <h1>Reader</h1>
  <p class="sub">iPad Air · Omarchy A · touch, Wi-Fi, Folio, Firefox</p>
  <div class="grid">
    <a class="card" href="https://standardebooks.org/ebooks"><b>Standard Ebooks</b><span>Public-domain classics, carefully edited</span></a>
    <a class="card" href="https://www.gutenberg.org/"><b>Project Gutenberg</b><span>70,000+ free books</span></a>
    <a class="card" href="https://en.wikipedia.org/wiki/Main_Page"><b>Wikipedia</b><span>Reader mode works well</span></a>
    <a class="card" href="https://news.ycombinator.com/"><b>Hacker News</b><span>Light text, quick to load</span></a>
    <a class="card" href="https://www.bbc.com/news"><b>BBC News</b><span>Text-first news</span></a>
    <a class="card" href="https://openlibrary.org/"><b>Open Library</b><span>Borrow and read</span></a>
  </div>
  <form action="https://duckduckgo.com/" method="get">
    <input name="q" placeholder="Search the web" autocomplete="off">
    <button type="submit">Search</button>
  </form>
</main></body></html>
EOF
chown -R "$TABLET:$TABLET" "$HOME_DIR/reader-home"

say "Firefox profile and prefs"
PROFILE="$HOME_DIR/.mozilla/firefox/reader.default"
install -d -o "$TABLET" -g "$TABLET" "$PROFILE" "$HOME_DIR/.mozilla/firefox"
cat > "$PROFILE/user.js" <<EOF
// Reader-oriented profile for a 1 GB, CPU-rendered iPad Air.
user_pref("browser.startup.homepage", "file://$HOME_DIR/reader-home/index.html");
user_pref("browser.startup.page", 1);
user_pref("browser.newtabpage.enabled", false);
user_pref("browser.newtabpage.activity-stream.feeds.section.topstories", false);
user_pref("browser.newtabpage.activity-stream.showSponsored", false);
user_pref("browser.newtabpage.activity-stream.showSponsoredTopSites", false);
user_pref("extensions.pocket.enabled", false);
user_pref("browser.uidensity", 2);
user_pref("browser.tabs.inTitlebar", 0);
user_pref("gfx.webrender.software", true);
user_pref("gfx.canvas.accelerated", false);
user_pref("layers.acceleration.disabled", true);
user_pref("dom.ipc.processCount", 1);
user_pref("browser.tabs.unloadOnLowMemory", true);
user_pref("browser.cache.memory.capacity", 32768);
user_pref("browser.sessionstore.interval", 60000);
user_pref("toolkit.cosmeticAnimations.enabled", false);
user_pref("browser.ui.animations", false);
user_pref("privacy.trackingprotection.enabled", true);
user_pref("toolkit.telemetry.enabled", false);
user_pref("datareporting.policy.dataSubmissionEnabled", false);
user_pref("browser.reader.detectedFirst", true);
user_pref("reader.color_scheme", "sepia");
user_pref("reader.font_size", 6);
user_pref("reader.line_height", 3);
EOF
cat > "$HOME_DIR/.mozilla/firefox/profiles.ini" <<'EOF'
[General]
StartWithLastProfile=1
Version=2

[Profile0]
Name=reader
IsRelative=1
Path=reader.default
Default=1
EOF
chown -R "$TABLET:$TABLET" "$HOME_DIR/.mozilla"

say "Firefox policies (uBlock, homepage, no telemetry)"
install -d /etc/firefox/policies
cat > /etc/firefox/policies/policies.json <<EOF
{
  "policies": {
    "Homepage": {
      "URL": "file://$HOME_DIR/reader-home/index.html",
      "StartPage": "homepage"
    },
    "ExtensionSettings": {
      "uBlock0@raymondhill.net": {
        "installation_mode": "force_installed",
        "install_url": "https://addons.mozilla.org/firefox/downloads/latest/ublock-origin/latest.xpi"
      }
    },
    "DisableTelemetry": true,
    "DisableFirefoxStudies": true,
    "DisablePocket": true,
    "OverrideFirstRunPage": "",
    "OverridePostUpdatePage": ""
  }
}
EOF

say "default readers"
runuser -u "$TABLET" -- xdg-mime default folio.desktop application/epub+zip 2>/dev/null || true
runuser -u "$TABLET" -- xdg-mime default folio.desktop application/x-mobipocket-ebook 2>/dev/null || true
runuser -u "$TABLET" -- xdg-mime default zathura.desktop application/pdf 2>/dev/null || true

say "night light (autostart)"
AUTOSTART="$HOME_DIR/.config/labwc/autostart"
install -d -o "$TABLET" -g "$TABLET" "$(dirname "$AUTOSTART")"
if ! grep -q 'reader-night-light' "$AUTOSTART" 2>/dev/null; then
  cat >> "$AUTOSTART" <<'EOF'

# reader-night-light: warm the panel in the evening; harmless if unsupported.
if command -v wlsunset >/dev/null 2>&1; then
  wlsunset -t 3500 -T 6500 >/dev/null 2>&1 &
fi
EOF
fi
chown "$TABLET:$TABLET" "$AUTOSTART"

say "done"
echo "Firefox profile: $PROFILE"
echo "Start page:      $HOME_DIR/reader-home/index.html"
echo "Reboot once to activate zram and the Firefox policies."
