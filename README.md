# Tech Lab Easter-Egg CTF

A tiny bash CTF hidden on the shared lab PC (Linux Mint). Stick a post-it on the
desk with a fake "guest" login. Whoever types it in starts the game.

## Flow

1. Someone finds the post-it: `guest` / `letmein2024`.
2. They log in. A fullscreen terminal opens and plays a ~7s ASCII intro:
   matrix rain, then the banner, then a short game summary.
3. The animation can't be skipped (keys and Ctrl-C are ignored); each summary page waits for a key press.
4. They land in a shell as `guest`, with no panel or menu, and hunt for 3 flags.
5. Submitting the last flag as `guest` unlocks the prize: the real desktop starts.

## Files

| File | Purpose |
|------|---------|
| `setup.sh` | Installs (or removes) everything. Run as root. |
| `intro.sh` | The animation. Pure bash + `tput`. |
| `banner.txt` | ASCII art shown after the rain. |

`setup.sh` installs to the machine:

- users `guest` (post-it login) and `warden` (fake boss, password locked)
- `/opt/ctf/` with `intro.sh`, `banner.txt`, `README` (hints), `session.sh`, `rc`, `.hashes`
- `/usr/local/bin/flag` (flag checker)
- `/etc/sudoers.d/ctf` (the deliberate misconfig)
- `/var/lib/ctf/.vault` (flag 3, readable only by `warden`, outside his home so a home dump cannot grab flag 2 and 3 in one shot)
- `/usr/share/xsessions/ctf.desktop` (locked session: terminal only, then desktop)
- `/var/lib/AccountsService/users/guest` (makes that session guest's default)
- `~guest/.bash_profile` (starts the intro on tty / ssh login)

## Install / remove

```bash
sudo ./setup.sh            # install (re-run to lock the desktop again)
sudo ./setup.sh --remove   # delete users, files, sudoers rule
```

To change the post-it password, edit `PASS` at the top of `setup.sh` and re-run.

## Safety

- No real privilege escalation exists. The "boss" `warden` is an ordinary
  unprivileged user with no sudo rights and a locked password.
- The only sudo rule lets `guest` run `/usr/bin/find` **as `warden`**, never as
  root. `setup.sh` validates it with `visudo -cf` and aborts if invalid.
- `guest` is not in the `sudo` group.
- The desktop lock is only part of the game, not a security control: picking
  another session at the login screen skips it.
- `guest` is still a normal login, so anyone with the post-it can use the PC.
  Remove the user when the game is over.

## Solution (spoilers)

<details>
<summary>Show walkthrough</summary>

| # | Flag | How |
|---|------|-----|
| 1 | `FLAG{dotfiles_hide_things}` | `ls -a`, then `cat .not_here` |
| 2 | `FLAG{sudo_find_is_a_shell}` | `sudo -l` shows `find` runnable as `warden`. First `cd /tmp` (the spawned bash inherits the working directory; warden cannot enter `/home/guest`). Then `sudo -u warden find /home/warden -exec /bin/bash \; -quit` (`-quit` = exactly one shell, not one per file). Inside: `cat /home/warden/flag2.txt` |
| 3 | `FLAG{history_never_forgets}` | As `warden`: `cat ~/.bash_history` reveals only the path `/var/lib/ctf/.vault`, then `cat /var/lib/ctf/.vault` |

Submit with `flag FLAG{...}`. Flags are stored only as SHA-256 hashes in
`/opt/ctf/.hashes`, so they can't be grepped out of the checker.

</details>

## Ideas to extend

- A writable script run by a cron job (as `warden`).
- A SUID helper binary owned by `warden`.
- A fourth flag hidden in a stripped binary (`strings`).

## Troubleshooting

- **Normal desktop appears right after login:** check that "TechLab CTF" is the
  selected session at the login screen (reboot once after install). The session
  also falls back to the desktop if the terminal exits immediately; it needs
  `gnome-terminal`, `xfce4-terminal`, `mate-terminal` or `xterm`.
- **Boxes instead of characters in the rain:** the font lacks katakana. Edit the
  `chars=` line in `intro.sh`.
- **`sudo -u warden find` gives "Permission denied" on `.` or the spawned shell
  behaves broken:** the spawned bash inherits your cwd, and without `-quit`
  find starts one shell per matched file. Do `cd /tmp` first, then
  `sudo -u warden find /home/warden -exec /bin/bash \; -quit`. As root you can
  also `chmod 755 /home/guest` so `find .` works from the home directory.
- **Test the intro without installing:** `./intro.sh banner.txt`
