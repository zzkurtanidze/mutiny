#!/bin/bash
# mutiny installer — puts this setup onto an Omarchy machine.
# Safe to re-run. Anything it replaces is kept as <file>.bak-mutiny.
# Boot picker / disk unlock are NOT touched here; see README (optional, needs sudo).
set -euo pipefail
R="$(cd "$(dirname "$0")" && pwd)"
put() {  # put <src> <dest>
  mkdir -p "$(dirname "$2")"
  if [ -e "$2" ] && ! cmp -s "$1" "$2" 2>/dev/null; then cp -a "$2" "$2.bak-mutiny"; fi
  cp -a "$1" "$2"
}
putdir() {  # putdir <srcdir> <destdir>
  if [ -d "$2" ]; then rm -rf "$2.bak-mutiny"; cp -a "$2" "$2.bak-mutiny"; fi
  mkdir -p "$2"; cp -a "$1/." "$2/"
}
echo "› hyprland";  for f in "$R"/hypr/*; do put "$f" "$HOME/.config/hypr/$(basename "$f")"; done
echo "› shell";     put "$R/omarchy/shell.json" "$HOME/.config/omarchy/shell.json"
for f in "$R"/omarchy/extensions/*; do put "$f" "$HOME/.config/omarchy/extensions/$(basename "$f")"; done
echo "› plugins";   for p in "$R"/omarchy/plugins/*/; do putdir "$p" "$HOME/.config/omarchy/plugins/$(basename "$p")"; done
echo "› theme";     putdir "$R/omarchy/themes/sage" "$HOME/.config/omarchy/themes/sage"
put "$R/omarchy/10-owe-sync" "$HOME/.config/omarchy/hooks/theme-set.d/10-owe-sync"
echo "› scripts";   for f in "$R"/bin/*; do put "$f" "$HOME/.local/bin/$(basename "$f")"; done
echo "› apps";      for a in still files settings; do
  "$R/$a/bin/install" || echo "  $a did not build. the apps need base-devel, qt6-declarative, qt6-multimedia and layer-shell-qt"
done
echo "› tmux";      put "$R/tmux/tmux.conf" "$HOME/.config/tmux/tmux.conf"
for p in tpm tmux-resurrect tmux-continuum tmux-open; do
  [ -d "$HOME/.tmux/plugins/$p" ] || git clone -q --depth 1 "https://github.com/tmux-plugins/$p" "$HOME/.tmux/plugins/$p"
done
echo "› wallpapers"; putdir "$R/wallpapers/daylight" "$HOME/.local/share/sage-daylight"
echo "› boot assets"; putdir "$R/boot/refind" "$HOME/.local/share/sage-refind"; putdir "$R/boot/limine" "$HOME/.local/share/sage-boot"
echo "› services";  for f in "$R"/systemd/*; do put "$f" "$HOME/.config/systemd/user/$(basename "$f")"; done
systemctl --user daemon-reload
systemctl --user enable --now sage-daylight.timer tmux-save.timer >/dev/null
mkdir -p "$HOME/.config/mutiny"; [ -f "$HOME/.config/mutiny/machine.env" ] || \
  printf '# Machine-specific values for mutiny scripts. Not published.\n# WIN_ESP_GUID=<PARTUUID of the Windows EFI partition, for the boot picker>\n' > "$HOME/.config/mutiny/machine.env"
echo "› apply"
omarchy theme set sage >/dev/null 2>&1 || true
hyprctl reload >/dev/null 2>&1 || true
omarchy restart shell >/dev/null 2>&1 || true
sage-daylight --force || true
echo
echo "mutiny is in. optional, see README: sage-refind-setup (boot picker), sage-fast-unlock (faster unlock)."
