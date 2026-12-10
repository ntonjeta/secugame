# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this is

A small bash easter-egg CTF for a shared lab PC (Linux Mint). Someone logs in as `guest` using credentials from a post-it, sees an ASCII intro, then hunts for 3 flags. All sources are in `ctf/`. There is no build step and no test suite.

## Commands

Run from `ctf/`:

```bash
bash -n setup.sh intro.sh    # syntax check
./intro.sh banner.txt        # preview the intro without installing
sudo ./setup.sh              # install (safe to re-run)
sudo ./setup.sh --remove     # delete users, files, sudoers rule
```

`setup.sh` creates real users and writes to `/etc/sudoers.d/`, `/opt/ctf/` and `/usr/local/bin/`, so it changes whatever machine it runs on.

## Architecture

`setup.sh` is the only entry point. It copies `intro.sh` and `banner.txt` to `/opt/ctf/`, and generates everything else from inline heredocs and `echo`/`printf`: the in-game hints (`/opt/ctf/README`, not the repo `README.md`), the `flag` checker, `session.sh` and `rc`, the X session entry, guest's `.bash_profile`, the sudoers rule, and the flag files. To change any of those, edit `setup.sh`.

The intro has two triggers: on desktop login, guest's default X session runs `session.sh`, whose fullscreen terminal sources `rc`; on tty/ssh login, `.bash_profile` runs `intro.sh`.

Desktop unlock: `flag` creates `~guest/.ctf_unlocked` on the last flag, the `PROMPT_COMMAND` in `rc` closes the shell, and `session.sh` starts the real desktop. Re-running `setup.sh` deletes the marker and wipes both users' shell/editor history files, so a flag typed or viewed in a previous playthrough cannot leak into the next one. Guest's login shells set `HISTFILE=/dev/null` for the same reason (`~guest` is mode 755 and world-readable).

Game chain: flag 1 is a dotfile in guest's home; flag 2 needs `sudo -u warden find ... -exec`; flag 3 lives in `/var/lib/ctf/.vault` (outside warden's home, warden-only), and as `warden` its path is revealed via `~/.bash_history` (400, so the spawned shell cannot clobber it).

## Keep in sync

- Flag values: `F1`–`F3` in `setup.sh` and the walkthrough table in `README.md`. `/opt/ctf/.hashes` is derived from them, one per line, and the line number is the flag number.
- Flag count: hardcoded in the `flag` checker (`$n/3`, final-flag test), `intro.sh` summary, `banner.txt` and `README.md`.
- Credentials: `GUEST`/`PASS` at the top of `setup.sh`, also quoted in `README.md`. The `intro.sh` summary names `guest` and `warden` literally.
- Anything newly installed by `setup.sh` needs matching cleanup in its `--remove` branch.

## Safety invariants

The privilege escalation is deliberately fake and must stay that way:

- The only sudo rule lets `guest` run `/usr/bin/find` as `warden`, never as root. It is validated with `visudo -cf`.
- `warden` is unprivileged, has no sudo rights and has a locked password.
- `guest` is not in the `sudo` group.

Flags are stored for the checker only as SHA-256 hashes, so they can't be grepped out of it.
