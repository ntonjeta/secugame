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
  rm -f /usr/share/xsessions/ctf.desktop "/var/lib/AccountsService/users/$GUEST"
  userdel -r "$GUEST" 2>/dev/null || true
  userdel -r "$WARDEN" 2>/dev/null || true
  rm -rf /opt/ctf /var/lib/ctf
  echo "removed"; exit 0
fi

id "$GUEST"  &>/dev/null || useradd -m -s /bin/bash "$GUEST"
id "$WARDEN" &>/dev/null || useradd -m -s /bin/bash "$WARDEN"
echo "$GUEST:$PASS" | chpasswd
passwd -l "$WARDEN" >/dev/null          # warden: no direct login
chmod 755 "/home/$GUEST"                # useradd gives 700; warden must traverse it for `sudo -u warden find .`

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
# flag 3: history only reveals the vault path. The value lives outside
# warden's home, so one `find /home/warden -exec cat {} +` cannot dump both
# flags in one shot. History is 400: the spawned warden shell would otherwise
# overwrite ~/.bash_history on exit and brick the level for later players.
printf 'ls\ncd /opt/ctf\necho $CTF3 > /var/lib/ctf/.vault\nexit\n' > "/home/$WARDEN/.bash_history"
rm -f "/home/$WARDEN/.vault"
chmod 700 "/home/$WARDEN"
chmod 400 "/home/$WARDEN/.bash_history"
chmod 600 "/home/$WARDEN/flag2.txt"
chown -R "$WARDEN:$WARDEN" "/home/$WARDEN"
mkdir -p /var/lib/ctf
echo "$F3" > /var/lib/ctf/.vault
chown root:root /var/lib/ctf
chmod 755 /var/lib/ctf
chown "$WARDEN:$WARDEN" /var/lib/ctf/.vault
chmod 600 /var/lib/ctf/.vault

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
if [ "$n" = 3 ]; then
  if [ "$(id -un)" = guest ]; then
    touch "$HOME/.ctf_unlocked"
    echo "ALL DONE. tell the lab you won."
    echo "Your prize: the desktop. It unlocks when you are back at your first prompt."
  else
    echo "Almost there: 'exit' back to guest and submit this flag again."
  fi
fi
exit 0
CHK
chmod 755 /usr/local/bin/flag

# trigger: intro on guest login (Mint desktop session + plain tty/ssh)
install -m 755 "$DIR/intro.sh" /opt/ctf/intro.sh
cat > "/home/$GUEST/.bash_profile" <<'P'
[ -t 1 ] && /opt/ctf/intro.sh
[ -f ~/.bashrc ] && . ~/.bashrc
P
# desktop login: guest gets a locked session (terminal only) until the last flag
cat > /opt/ctf/rc <<'RC'
[ -f ~/.bashrc ] && . ~/.bashrc
/opt/ctf/intro.sh
# once unlocked, close this shell so session.sh can start the desktop
PROMPT_COMMAND='[ -e ~/.ctf_unlocked ] && { echo "unlocking desktop..."; sleep 5; exit; }'
RC
chmod 644 /opt/ctf/rc

cat > /opt/ctf/session.sh <<'S'
#!/usr/bin/env bash
# X session: fullscreen terminal until ~/.ctf_unlocked exists, then the real desktop.
term() {   # must block until the terminal window is closed
  local sh=(bash --rcfile /opt/ctf/rc -i)
  if   command -v gnome-terminal >/dev/null; then gnome-terminal --wait --full-screen -- "${sh[@]}"
  elif command -v xfce4-terminal >/dev/null; then xfce4-terminal --disable-server --fullscreen -x "${sh[@]}"
  elif command -v mate-terminal  >/dev/null; then mate-terminal --disable-factory --full-screen -x "${sh[@]}"
  else xterm -fullscreen -e "${sh[@]}"; fi
}

if [ "$(id -un)" = guest ] && [ ! -e ~/.ctf_unlocked ]; then
  # bare window manager: fullscreen and keyboard focus, no panel or menu
  wm_pid=
  for wm in muffin marco xfwm4 metacity openbox; do
    command -v "$wm" >/dev/null && { "$wm" & wm_pid=$!; break; }
  done
  while [ ! -e ~/.ctf_unlocked ]; do
    start=$SECONDS
    term
    # terminal died at once: it is broken, so do not trap the user on a black screen
    (( SECONDS - start < 3 )) && break
  done
  [ -n "$wm_pid" ] && kill "$wm_pid" 2>/dev/null && wait "$wm_pid" 2>/dev/null
fi

if command -v cinnamon-session >/dev/null; then
  export XDG_CURRENT_DESKTOP=X-Cinnamon DESKTOP_SESSION=cinnamon
  exec cinnamon-session --session cinnamon
elif command -v mate-session >/dev/null; then
  export XDG_CURRENT_DESKTOP=MATE DESKTOP_SESSION=mate
  exec mate-session
else
  export XDG_CURRENT_DESKTOP=XFCE DESKTOP_SESSION=xfce
  exec startxfce4
fi
S
chmod 755 /opt/ctf/session.sh

mkdir -p /usr/share/xsessions /var/lib/AccountsService/users
cat > /usr/share/xsessions/ctf.desktop <<'D'
[Desktop Entry]
Type=Application
Name=TechLab CTF
Exec=/opt/ctf/session.sh
D
chmod 644 /usr/share/xsessions/ctf.desktop
# make it guest's default session at the login screen
printf '[User]\nXSession=ctf\nSystemAccount=false\n' > "/var/lib/AccountsService/users/$GUEST"
systemctl try-restart accounts-daemon 2>/dev/null || true

# re-running resets the game; also drop the autostart files of older installs
rm -f "/home/$GUEST/.ctf_unlocked" "/home/$GUEST/.config/autostart/ctf.desktop" /opt/ctf/launch.sh
chown "$GUEST:$GUEST" "/home/$GUEST/.bash_profile"
echo "installed. post-it: $GUEST / $PASS"
