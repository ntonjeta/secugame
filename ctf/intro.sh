#!/usr/bin/env bash
# ~12s ASCII intro: matrix rain (4s) -> big title (4.5s) -> banner reveal (1.5s) -> cow explains the game (3 pages).
# Cannot be skipped or interrupted. Pure bash + tput.
BANNER="${1:-/opt/ctf/banner.txt}"
cols=$(tput cols 2>/dev/null || echo 80); rows=$(tput lines 2>/dev/null || echo 24)
[ "$cols" -gt 200 ] && cols=200
trap 'stty echo 2>/dev/null; tput cnorm; tput sgr0; clear; restore_colors' EXIT
trap '' INT QUIT TSTP                    # no Ctrl-C / Ctrl-\ / Ctrl-Z
stty -echo 2>/dev/null                   # keypresses don't mess up the screen

# --- theme: force dark canvas via OSC 10/11, then ask what the background
# actually is. Terminals that honor it report our dark color -> bright palette.
# Terminals that refuse (light theme) report their light bg -> dark palette.
# No answer (e.g. alacritty) -> assume dark.
restore_colors() { printf '\e]110\e\\\e]111\e\\'; }   # reset fg/bg to user theme
printf '\e]11;rgb:1c1c/1c1c/1c1c\e\\\e]10;rgb:d4d4/d4d4/d4d4\e\\\e]11;?\e\\'
raw='' ch
while IFS= read -rsn1 -t 0.4 ch < /dev/tty 2>/dev/null; do raw+=$ch; done
LIGHT=0
if [[ $raw =~ rgb:([0-9a-fA-F]{1,2})[0-9a-fA-F]*/([0-9a-fA-F]{1,2})[0-9a-fA-F]*/([0-9a-fA-F]{1,2}) ]]; then
  lum=$(( 16#${BASH_REMATCH[1]} + 16#${BASH_REMATCH[2]} + 16#${BASH_REMATCH[3]} ))
  (( lum > 384 )) && LIGHT=1             # avg channel > 128/255 = light background
fi
if (( LIGHT )); then                      # readable-on-white set
  HEAD='0;36' TRAIL='0;32' S1='0;32' S2='0;36' S3='0;31' BAR='0;33' BUB='0;34'
else                                      # readable-on-dark set
  HEAD='1;36' TRAIL='0;32' S1='1;32' S2='1;36' S3='1;31' BAR='1;33' BUB='0;36'
fi
tput civis; clear
tick() { sleep "$1"; }

# --- 1. rain: 80 frames x 0.05s, every column ---
chars='01abcdef#$%&*+<>/\|ﾊﾐﾋｰｳｼﾅﾓﾆｻ'
nch=${#chars}
declare -a y; for ((c=0;c<cols;c++)); do y[c]=$((RANDOM%rows)); done
# seed whole screen with trail-color chars so frame 0 is already full-screen
seed=''
for ((r=0;r<rows;r++)); do
  line=''
  for ((c=0;c<cols;c++)); do line+=${chars:RANDOM%nch:1}; done
  seed+=$'\e'"[$((r+1));1H\e[${TRAIL}m${line}"
done
printf '%s' "$seed"
for ((f=0; f<80; f++)); do
  frame=''
  for ((c=0;c<cols;c++)); do
    ch=${chars:RANDOM%nch:1}
    frame+=$'\e'"[$((y[c]+1));$((c+1))H\e[${HEAD}m${ch}"
    p=$(( (y[c]+rows-1)%rows ))
    frame+=$'\e'"[$((p+1));$((c+1))H\e[${TRAIL}m${ch}"
    y[c]=$(( (y[c]+1)%rows ))
  done
  printf '%s' "$frame"
  tick 0.05
done
tput sgr0; clear

# --- 2. full-screen title: 3 slides x 1.5s ---
declare -A F=(
[A]=".###. #...# ##### #...# #...#"  [C]=".#### #.... #.... #.... .####"
[D]="####. #...# #...# #...# ####."  [E]="##### #.... ####. #.... #####"
[G]=".#### #.... #..## #...# .####"  [H]="#...# #...# ##### #...# #...#"
[I]="##### ..#.. ..#.. ..#.. #####"  [K]="#...# #..#. ###.. #..#. #...#"
[L]="#.... #.... #.... #.... #####"  [M]="#...# ##.## #.#.# #...# #...#"
[N]="#...# ##..# #.#.# #..## #...#"  [O]=".###. #...# #...# #...# .###."
[R]="####. #...# ####. #..#. #...#"  [S]=".#### #.... .###. ....# ####."
[T]="##### ..#.. ..#.. ..#.. ..#.."  [U]="#...# #...# #...# #...# .###."
[V]="#...# #...# #...# .#.#. ..#.."  [W]="#...# #...# #.#.# ##.## #...#"
[Y]="#...# .#.#. ..#.. ..#.. ..#.."
)
F[" "]="..... ..... ..... ..... ....."
F["'"]="..#.. ..#.. ..... ..... ....."
F[","]="..... ..... ..... ..#.. .#..."
F["."]="..... ..... ..... ..... ..#.."

# slide COLOR LINE... : draw lines as big block letters, scaled to fill the terminal
slide() {
  local color=$1; shift
  local w=0 h=$(( $#*6-1 )) sx sy W H t i j k n row out px g
  for t; do (( ${#t}*6-1 > w )) && w=$(( ${#t}*6-1 )); done
  W=$(tput cols 2>/dev/null || echo 80); H=$(tput lines 2>/dev/null || echo 24)
  sx=$((W/w)); sy=$((H/h))
  clear
  if (( sx<1 || sy<1 )); then      # terminal too small: plain centered text
    n=$(( (H-$#)/2 + 1 )); (( n<1 )) && n=1
    for t; do
      j=$(( (W-${#t})/2 + 1 )); (( j<1 )) && j=1
      printf '\e[%d;%dH\e[%sm%s' $((n++)) "$j" "$color" "$t"
    done
  else
    (( sx > sy*2 )) && sx=$((sy*2))  # keep letters from getting too wide
    (( sy > sx*2 )) && sy=$((sx*2))  # ...or too tall
    n=$(( (H-h*sy)/2 + 1 ))
    for t; do
      for ((row=0; row<5; row++)); do
        out=
        for ((i=0; i<${#t}; i++)); do
          read -ra g <<< "${F[${t:i:1}]}"
          for ((j=0; j<5; j++)); do
            px=' '; [ "${g[row]:j:1}" = '#' ] && px='█'
            for ((k=0; k<sx; k++)); do out+=$px; done
          done
          (( i < ${#t}-1 )) && for ((k=0; k<sx; k++)); do out+=' '; done
        done
        for ((k=0; k<sy; k++)); do
          printf '\e[%d;%dH\e[%sm%s' $((n++)) $(( (W-${#out})/2 + 1 )) "$color" "$out"
        done
      done
      n=$((n+sy))                   # gap between lines
    done
  fi
  tick 1.5
}
slide "$S1" "HACKANGELO" "SECURITY" "ADVICE"
slide "$S2" "YOU'RE IN" "OUR DOMAIN" "NOW."
slide "$S3" "DON'T USE" "MANUAL"
tput sgr0; clear

# --- 3. banner reveal: line by line, ~1.5s ---
mapfile -t L < "$BANNER"
top=$(( (rows-${#L[@]})/2 )); [ $top -lt 0 ] && top=0
step=$(awk "BEGIN{printf \"%.3f\", 1.5/(${#L[@]}+1)}")
for i in "${!L[@]}"; do
  printf "\e[${S1}m\e[%d;3H%s" $((top+i+1)) "${L[i]}"
  tick "$step"
done

# --- 4. a cow explains the game: 3 pages, any key turns the page ---
# say: print stdin in a cowsay-style speech bubble (no cowsay package needed)
say() {
  local L w=0 l bar
  mapfile -t L
  for l in "${L[@]}"; do (( ${#l} > w )) && w=${#l}; done
  printf -v bar '%*s' $((w+2)) ''
  clear
  printf "\e[${BAR}m %s\n" "${bar// /_}"
  printf "\e[${BUB}m"
  for l in "${L[@]}"; do printf '| %-*s |\n' "$w" "$l"; done
  printf ' %s\n' "${bar// /-}"
  cat <<'COW'
        \   ^__^
         \  (oo)\_______
            (__)\       )\/\
                ||----w |
                ||     ||
COW
  printf '\e[0m'
  # stdin is the page text here, so keys must be read from the terminal
  # drop buffered / auto-repeating keys: wait for 0.3s of silence, max 3s
  local t0=$SECONDS
  while read -rsn1 -t 0.3 < /dev/tty 2>/dev/null; do
    (( SECONDS - t0 > 3 )) && break
  done
  read -rsn1 < /dev/tty
}

say <<'P1'
Moo. Welcome, intruder.

You found a post-it with a password, and now you are
logged in as 'guest', a user with almost no power.

Somewhere on this machine 3 secret flags are hidden.
A flag is a piece of text that looks like this:

        FLAG{some_words_here}

Your mission: find all three of them.
Succeed, and you are granted the use of our PC:
the full desktop unlocks for you.

                              [1/3] press any key
P1

say <<'P2'
How the game works.

There are 3 levels, one flag each.
Each flag is harder to get than the one before.

You start as 'guest'. There is also another user
on this machine, called 'warden'. To go all the way,
you will need to find a way into warden's world.

Everything you need is already on this PC.
How to get it is up to you.

                              [2/3] press any key
P2

say <<'P3'
Found one? Check it with:   flag FLAG{...}

Useful commands:   ls -a    cat    sudo -l
Stuck?             cat /opt/ctf/README
How to abuse a command:   gtfobins.github.io

One rule: this is a shared lab PC. Have fun, but
do not delete or break anything.

GOOD LUCK. The cow is watching you.

                       [3/3] press any key to start
P3
