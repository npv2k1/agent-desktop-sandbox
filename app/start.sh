#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
: "${MCP_TOKEN:?}" "${DESKTOP_PASSWORD:?}"
if [[ ${1:-} != session ]]; then
    export XDG_RUNTIME_DIR="/run/user/$(id -u)"
    export XAUTHORITY="$XDG_RUNTIME_DIR/Xauthority"
    touch "$XAUTHORITY"
    chmod 600 "$XAUTHORITY"
    xauth add "$DISPLAY" . "$(mcookie)"
    exec dbus-run-session -- bash start.sh session
fi
export -n MCP_TOKEN DESKTOP_PASSWORD
Xvfb "$DISPLAY" -screen 0 "${RESOLUTION:-1600x900}x24" -nolisten tcp -auth "$XAUTHORITY" &
for i in {1..100}; do
    xdpyinfo >/dev/null 2>&1 && break
    sleep .1
done
xdpyinfo >/dev/null
gsettings set org.gnome.desktop.interface toolkit-accessibility true
config="$HOME/.config/xfce4/xfconf/xfce-perchannel-xml"
mkdir -p "$config" "$HOME/Desktop" "$HOME/Downloads"
if [[ ! -e "$config/xfce4-panel.xml" && -f /etc/xdg/xfce4/panel/default.xml ]]; then
    cp /etc/xdg/xfce4/panel/default.xml "$config/xfce4-panel.xml"
fi
agent-desktop status >/dev/null
xfsettingsd &
xfwm4 --compositor=off &
xfdesktop &
xfce4-panel &
x11vnc -localhost -no6 -display "$DISPLAY" -rfbport 5900 -forever -shared -nopw -quiet &
MCP_TOKEN="$MCP_TOKEN" DESKTOP_PASSWORD="$DESKTOP_PASSWORD" /usr/bin/python3 server.py &
wait -n || true
echo 'A desktop service exited' >&2
exit 1
