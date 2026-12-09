# Tech Lab Easter-Egg CTF

A tiny bash CTF hidden on the shared lab PC (Linux Mint). Stick a post-it on the
desk with a fake "guest" login. Whoever types it in starts the game.

## Flow

1. Someone finds the post-it: `guest` / `letmein2024`.
2. They log in. A fullscreen terminal opens and plays a ~7s ASCII intro:
   matrix rain, then the banner, then a short game summary.
3. Any key skips the animation; the summary waits for a key press.
4. They land in a normal shell as `guest` and hunt for 3 flags.

## Files

| File | Purpose |
|------|---------|
| `setup.sh` | Installs (or removes) everything. Run as root. |
| `intro.sh` | The animation. Pure bash + `tput`. |
| `banner.txt` | ASCII art shown after the rain. |

`setup.sh` installs to the machine:

- users `guest` (post-it login) and `warden` (fake boss, password locked)
- `/opt/ctf/` with `intro.sh`, `banner.txt`, `README` (hints), `launch.sh`, `.hashes`
- `/usr/local/bin/flag` (flag checker)
- `/etc/sudoers.d/ctf` (the deliberate misconfig)
- `~guest/.config/autostart/ctf.desktop` (starts the intro on desktop login)
- `~guest/.bash_profile` (starts the intro on tty / ssh login)

## Install / remove

```bash
sudo ./setup.sh            # install (safe to re-run)
sudo ./setup.sh --remove   # delete users, files, sudoers rule
```

To change the post-it password, edit `PASS` at the top of `setup.sh` and re-run.

## Safety

- No real privilege escalation exists. The "boss" `warden` is an ordinary
  unprivileged user with no sudo rights and a locked password.
- The only sudo rule lets `guest` run `/usr/bin/find` **as `warden`**, never as
  root. `setup.sh` validates it with `visudo -cf` and aborts if invalid.
- `guest` is not in the `sudo` group.
- `guest` is still a normal login, so anyone with the post-it can use the PC.
  Remove the user when the game is over.

## Solution (spoilers)

<details>
<summary>Show walkthrough</summary>

| # | Flag | How |
|---|------|-----|
| 1 | `FLAG{dotfiles_hide_things}` | `ls -a`, then `cat .not_here` |
| 2 | `FLAG{sudo_find_is_a_shell}` | `sudo -l` shows `find` runnable as `warden`. Run `sudo -u warden find . -exec /bin/bash \;`, then `cat /home/warden/flag2.txt` |
| 3 | `FLAG{history_never_forgets}` | As `warden`: `cat ~/.bash_history` points at `.vault`, then `cat ~/.vault` |

Submit with `flag FLAG{...}`. Flags are stored only as SHA-256 hashes in
`/opt/ctf/.hashes`, so they can't be grepped out of the checker.

</details>

## Ideas to extend

- A writable script run by a cron job (as `warden`).
- A SUID helper binary owned by `warden`.
- A fourth flag hidden in a stripped binary (`strings`).
- Block closing the terminal (kiosk session) if you want a stricter feel.

## Troubleshooting

- **No fullscreen terminal on login:** check that `gnome-terminal`, `xfce4-terminal`
  or `mate-terminal` exists. Otherwise `launch.sh` falls back to
  `x-terminal-emulator`.
- **Boxes instead of characters in the rain:** the font lacks katakana. Edit the
  `chars=` line in `intro.sh`.
- **Test the intro without installing:** `./intro.sh banner.txt`
