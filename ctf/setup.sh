#!/usr/bin/env bash
# Install / remove the lab easter-egg CTF. Run as root.
#   sudo ./setup.sh            install
#   sudo ./setup.sh --remove   uninstall
# Game users are unprivileged: no real root escalation exists.
set -euo pipefail

GUEST=guest          # user on the post-it
WARDEN=warden        # "boss" user, the privesc target (no real power)
PASS='letmein2024'   # password on the post-it
DIR="$(cd "$(dirname "$0")" && pwd)"

[ "$(id -u)" -eq 0 ] || { echo "run as root"; exit 1; }

if [ "${1:-}" = "--remove" ]; then
  rm -f /etc/sudoers.d/ctf /usr/local/bin/flag
  userdel -r "$GUEST" 2>/dev/null || true
  userdel -r "$WARDEN" 2>/dev/null || true
  rm -rf /opt/ctf
  echo "removed"; exit 0
fi

id "$GUEST"  &>/dev/null || useradd -m -s /bin/bash "$GUEST"
id "$WARDEN" &>/dev/null || useradd -m -s /bin/bash "$WARDEN"
echo "$GUEST:$PASS" | chpasswd
passwd -l "$WARDEN" >/dev/null          # warden: no direct login

mkdir -p /opt/ctf
install -m 644 "$DIR/banner.txt" /opt/ctf/banner.txt
cat > /opt/ctf/README <<'R'
Hints
 1. Not everything is shown by plain `ls`.
 2. Ask the system what you are allowed to run: sudo -l
 3. gtfobins.github.io is your friend.
R
chmod 644 /opt/ctf/README

# --- flags ---
F1='FLAG{dotfiles_hide_things}'
F2='FLAG{sudo_find_is_a_shell}'
F3='FLAG{history_never_forgets}'

# flag 1: hidden file in guest home
echo "$F1" > "/home/$GUEST/.not_here"
chown "$GUEST:$GUEST" "/home/$GUEST/.not_here"; chmod 600 "/home/$GUEST/.not_here"
echo "psst: warden lets you run something as him. check sudo -l" > "/home/$GUEST/note.txt"
chown "$GUEST:$GUEST" "/home/$GUEST/note.txt"

# flag 2: warden-only file, reached via sudo find
echo "$F2" > "/home/$WARDEN/flag2.txt"
echo "warden cmd history is in .bash_history. sloppy." >> "/home/$WARDEN/flag2.txt"
# flag 3: in warden's bash history
printf 'ls\ncd /opt/ctf\necho %s > /home/%s/.vault\nexit\n' "$F3" "$WARDEN" > "/home/$WARDEN/.bash_history"
echo "$F3" > "/home/$WARDEN/.vault"
chmod 700 "/home/$WARDEN"
chmod 600 "/home/$WARDEN"/{flag2.txt,.bash_history,.vault}
chown -R "$WARDEN:$WARDEN" "/home/$WARDEN"

# deliberate misconfig: guest may run find AS WARDEN (not root)
echo "$GUEST ALL=($WARDEN) NOPASSWD: /usr/bin/find" > /etc/sudoers.d/ctf
chmod 440 /etc/sudoers.d/ctf
visudo -cf /etc/sudoers.d/ctf >/dev/null || { rm -f /etc/sudoers.d/ctf; echo "bad sudoers"; exit 1; }

# flag checker (flags stored as hashes, not greppable)
for f in "$F1" "$F2" "$F3"; do printf '%s' "$f" | sha256sum | cut -d' ' -f1; done > /opt/ctf/.hashes
chmod 644 /opt/ctf/.hashes
cat > /usr/local/bin/flag <<'CHK'
#!/usr/bin/env bash
[ -n "${1:-}" ] || { echo "usage: flag FLAG{...}"; exit 1; }
h=$(printf '%s' "$1" | sha256sum | cut -d' ' -f1)
n=$(grep -nx "$h" /opt/ctf/.hashes | cut -d: -f1)
[ -n "$n" ] || { echo "[-] nope"; exit 1; }
echo "[+] flag $n/3 correct!"
[ "$n" = 3 ] && echo "ALL DONE. tell the lab you won."
exit 0
CHK
chmod 755 /usr/local/bin/flag

# trigger: intro on guest login (Mint desktop session + plain tty/ssh)
install -m 755 "$DIR/intro.sh" /opt/ctf/intro.sh
cat > "/home/$GUEST/.bash_profile" <<'P'
[ -t 1 ] && /opt/ctf/intro.sh
[ -f ~/.bashrc ] && . ~/.bashrc
P
# desktop login: autostart a fullscreen terminal that plays intro, then stays as shell
mkdir -p "/home/$GUEST/.config/autostart"
cat > /opt/ctf/launch.sh <<'L'
#!/usr/bin/env bash
run='/opt/ctf/intro.sh; exec bash'
if   command -v gnome-terminal >/dev/null; then exec gnome-terminal --full-screen -- bash -c "$run"
elif command -v xfce4-terminal >/dev/null; then exec xfce4-terminal --fullscreen -x bash -c "$run"
elif command -v mate-terminal  >/dev/null; then exec mate-terminal --full-screen -x bash -c "$run"
else exec x-terminal-emulator -e bash -c "$run"; fi
L
chmod 755 /opt/ctf/launch.sh
cat > "/home/$GUEST/.config/autostart/ctf.desktop" <<'D'
[Desktop Entry]
Type=Application
Name=TechLab
Exec=/opt/ctf/launch.sh
X-GNOME-Autostart-enabled=true
D
chown -R "$GUEST:$GUEST" "/home/$GUEST/.bash_profile" "/home/$GUEST/.config"
echo "installed. post-it: $GUEST / $PASS"
