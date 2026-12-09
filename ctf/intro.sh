#!/usr/bin/env bash
# ~7s ASCII intro: matrix rain (4s) -> banner reveal (1.5s) -> game summary (1.5s).
# Any key skips. Pure bash + tput.
BANNER="${1:-/opt/ctf/banner.txt}"
cols=$(tput cols 2>/dev/null || echo 80); rows=$(tput lines 2>/dev/null || echo 24)
[ "$cols" -gt 200 ] && cols=200
trap 'tput cnorm; tput sgr0; clear' EXIT
tput civis; clear
tick() { read -rsn1 -t "$1" && exit 0; }   # sleep that a keypress interrupts

# --- 1. rain: 80 frames x 0.05s ---
chars='01abcdef#$%&*+<>/\|ﾊﾐﾋｰｳｼﾅﾓﾆｻ'
declare -a y; for ((c=0;c<cols;c++)); do y[c]=$((RANDOM%rows)); done
for ((f=0; f<80; f++)); do
  for ((c=0;c<cols;c+=2)); do
    ch=${chars:RANDOM%${#chars}:1}
    printf '\e[%d;%dH\e[1;37m%s' $((y[c]+1)) $((c+1)) "$ch"
    p=$(( (y[c]+rows-1)%rows )); printf '\e[%d;%dH\e[0;32m%s' $((p+1)) $((c+1)) "$ch"
    y[c]=$(( (y[c]+1)%rows ))
  done
  tick 0.05
done
tput sgr0; clear

# --- 2. banner reveal: line by line, ~1.5s ---
mapfile -t L < "$BANNER"
top=$(( (rows-${#L[@]})/2 )); [ $top -lt 0 ] && top=0
step=$(awk "BEGIN{printf \"%.3f\", 1.5/(${#L[@]}+1)}")
for i in "${!L[@]}"; do
  printf '\e[%d;3H\e[1;32m%s' $((top+i+1)) "${L[i]}"
  tick "$step"
done

# --- 3. game summary, typed line by line, ~1.5s ---
sum=(
"MISSION  Find 3 hidden flags on this machine."
"RULES    You start as 'guest'. Reach 'warden' to get further."
"TOOLS    ls -a | cat | sudo -l | gtfobins.github.io"
"SUBMIT   flag FLAG{...}"
"HINTS    cat /opt/ctf/README"
"GOOD LUCK. (press any key)"
)
r=$((top+${#L[@]}+1)); step=$(awk "BEGIN{printf \"%.3f\", 1.5/${#sum[@]}}")
for i in "${!sum[@]}"; do
  printf '\e[%d;3H\e[1;33m%s\e[0m' $((r+i)) "${sum[i]}"
  tick "$step"
done
tput cnorm
read -rsn1   # hold summary until a key is pressed
