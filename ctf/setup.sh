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

# reset: forget previous players. Warden's .bash_history below is the planted
# breadcrumb, so wipe the real history files first, then plant.
for h in "$GUEST" "$WARDEN"; do
  rm -f "/home/$h"/{.bash_history,.lesshst,.viminfo,.python_history,.nano_history,.history}
done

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
# guest's home is 755 (warden traversal): never let typed flags persist in history
export HISTFILE=/dev/null
P
# desktop login: guest gets a locked session (terminal only) until the last flag
cat > /opt/ctf/rc <<'RC'
[ -f ~/.bashrc ] && . ~/.bashrc
# guest's home is 755 (warden traversal): never let typed flags persist in history
export HISTFILE=/dev/null
/opt/ctf/intro.sh
# once unlocked, close this shell so session.sh can start the desktop
PROMPT_COMMAND='[ -e ~/.ctf_unlocked ] && { echo "unlocking desktop..."; sleep 5; exit; }'
RC
chmod 644 /opt/ctf/rc

cat > /opt/ctf/session.sh <<'S'
#!/usr/bin/env bash
# X session: fullscreen terminal until ~/.ctf_unlocked exists, then the real desktop.
log() { echo "$(date '+%F %T') $*" >> /tmp/ctf-session.log; }
log "start user=$(id -un) dbus=${DBUS_SESSION_BUS_ADDRESS:-none} marker=$([ -e ~/.ctf_unlocked ] && echo yes || echo no)"

# terminal emulators need a session bus; lightdm does not always give one to a
# bare xsessions entry, so start our own or the terminal dies instantly
if [ -z "${DBUS_SESSION_BUS_ADDRESS:-}" ] && command -v dbus-launch >/dev/null; then
  eval "$(dbus-launch --sh-syntax)"
  log "started own dbus bus"
fi

# each candidate must block until its window is closed
terms=(
  "gnome-terminal --wait --full-screen --"
  "xfce4-terminal --disable-server --fullscreen -x"
  "mate-terminal --disable-factory --full-screen -x"
  "xterm -fullscreen -e"
)
pick=0
term() {
  local i start code
  for (( i = pick; i < ${#terms[@]}; i++ )); do
    read -ra parts <<< "${terms[i]}"
    command -v "${parts[0]}" >/dev/null || { log "skip ${parts[0]} (not installed)"; continue; }
    log "launch ${parts[0]}"
    start=$SECONDS
    "${parts[@]}" bash --rcfile /opt/ctf/rc -i
    code=$?
    if (( SECONDS - start >= 3 )); then
      log "${parts[0]} closed after $(( SECONDS - start ))s (code $code)"
      return 0
    fi
    # died at once: broken here, remember it and try the next candidate
    log "${parts[0]} died after $(( SECONDS - start ))s (code $code), next candidate"
    pick=$(( i + 1 ))
  done
  return 1
}

if [ "$(id -un)" = guest ] && [ ! -e ~/.ctf_unlocked ]; then
  # bare window manager: fullscreen and keyboard focus, no panel or menu
  wm_pid= wm_cmd=
  for wm in muffin marco xfwm4 metacity openbox; do
    command -v "$wm" >/dev/null && { "$wm" & wm_pid=$!; wm_cmd=$wm; break; }
  done
  log "window manager: ${wm_cmd:-none}"
  while [ ! -e ~/.ctf_unlocked ]; do
    # do not trap the user on a black screen if no terminal works
    term || { log "no usable terminal, falling through to desktop"; break; }
  done
  if [ -n "$wm_cmd" ]; then
    # $! may be a wrapper pid; the real wm must die too, or it eats the black screen
    kill "$wm_pid" 2>/dev/null
    pkill -TERM -x "$wm_cmd" 2>/dev/null
    for i in 1 2 3 4 5; do pgrep -x "$wm_cmd" >/dev/null || break; sleep 1; done
    pkill -KILL -x "$wm_cmd" 2>/dev/null
    log "killed window manager $wm_cmd"
  fi
fi

log "starting desktop"
run_desktop() {  # returns 1 only if the command died at once (broken here)
  local start=$SECONDS code
  "$@" 2>> /tmp/ctf-session.log
  code=$?
  log "$* exited code=$code after $(( SECONDS - start ))s"
  (( SECONDS - start >= 5 ))
}
try_desktop() {
  command -v "$1" >/dev/null || { log "no $1, trying next"; return 1; }
  case "$1" in
    cinnamon-session) export XDG_CURRENT_DESKTOP=X-Cinnamon DESKTOP_SESSION=cinnamon ;;
    mate-session)     export XDG_CURRENT_DESKTOP=MATE DESKTOP_SESSION=mate ;;
    startxfce4)       export XDG_CURRENT_DESKTOP=XFCE DESKTOP_SESSION=xfce ;;
  esac
  run_desktop "$@"
}
try_desktop cinnamon-session --session cinnamon ||
try_desktop mate-session ||
try_desktop startxfce4 ||
log "no desktop could start"
log "ctf session ending"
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
# make it guest's default session at the login screen.
# accounts-daemon rewrites these files from its memory cache, so it must be
# stopped while we edit, then started so it loads the new value from disk.
systemctl stop accounts-daemon 2>/dev/null || true
mkdir -p /var/lib/AccountsService/users
printf '[User]\nXSession=ctf\nSystemAccount=false\n' > "/var/lib/AccountsService/users/$GUEST"
# lightdm fallback: some greeters read the per-user default from ~/.dmrc
printf '[Desktop]\nSession=ctf\n' > "/home/$GUEST/.dmrc"
chown "$GUEST:$GUEST" "/home/$GUEST/.dmrc"; chmod 644 "/home/$GUEST/.dmrc"
systemctl start accounts-daemon 2>/dev/null || systemctl try-restart accounts-daemon 2>/dev/null || true

# re-running resets the game; also drop the autostart files of older installs
rm -f "/home/$GUEST/.ctf_unlocked" "/home/$GUEST/.config/autostart/ctf.desktop" /opt/ctf/launch.sh /tmp/ctf-session.log
chown "$GUEST:$GUEST" "/home/$GUEST/.bash_profile"
echo "installed. post-it: $GUEST / $PASS"
