#!/bin/zsh
# Interactive MouseSwipe setup: asks for the main options, builds the app and installs it
# into ~/Applications with launch at login.
# Choices are saved to ~/.config/mouseswipe/config and offered as defaults next time.
set -euo pipefail
cd "$(dirname "$0")"

CONFIG_DIR="$HOME/.config/mouseswipe"
CONFIG="$CONFIG_DIR/config"

# Defaults (overridden by the saved config)
BUTTON=5
DISTANCE=500
DEADZONE=6
INVERT=n
INVERT_V=n
VERTICAL=y
PASSTHROUGH=y
[[ -f "$CONFIG" ]] && source "$CONFIG"

# Older configs used t/n (Polish "tak/nie") — normalize to y/n.
for v in INVERT INVERT_V VERTICAL PASSTHROUGH; do
  [[ ${(P)v} == t ]] && typeset -g "$v=y"
done

B=$'\e[1m'; D=$'\e[2m'; C=$'\e[36m'; G=$'\e[32m'; Y=$'\e[33m'; R=$'\e[0m'

header() { print -- "\n${B}${C}$1${R}"; [[ -n "${2:-}" ]] && print -- "${D}$2${R}"; }

ask_number() {   # ask_number VAR "question" min max
  local var=$1 prompt=$2 min=$3 max=$4 cur=${(P)1} ans
  while true; do
    read "ans?${prompt} ${D}[${cur}]${R}: "
    ans=${ans:-$cur}
    if [[ "$ans" == <-> ]] && (( ans >= min && ans <= max )); then
      typeset -g "$var=$ans"; return
    fi
    print -- "${Y}Enter a whole number from $min to $max.${R}"
  done
}

ask_yesno() {    # ask_yesno VAR "question"  (values: y/n)
  local var=$1 prompt=$2 cur=${(P)1} ans hint
  [[ $cur == y ]] && hint="Y/n" || hint="y/N"
  while true; do
    read "ans?${prompt} ${D}[${hint}]${R}: "
    ans=${${ans:-$cur}:l}
    case $ans in
      y|yes) typeset -g "$var=y"; return ;;
      n|no)  typeset -g "$var=n"; return ;;
    esac
    print -- "${Y}Answer y (yes) or n (no).${R}"
  done
}

print -- "${B}╭──────────────────────────────────────────╮"
print -- "│            MouseSwipe — setup            │"
print -- "╰──────────────────────────────────────────╯${R}"
print -- "${D}Press Enter to keep the value in brackets.${R}"

header "1. Mouse button" "Holding this button activates the gesture. 5 = MOUSE_5 (forward), 4 = MOUSE_4 (back), 3 = middle (wheel)."
ask_number BUTTON "Button number" 3 32

header "2. Sensitivity" "Mouse movement (px) equal to sliding one full Space. Lower = more sensitive (e.g. 300), higher = calmer (e.g. 800)."
ask_number DISTANCE "Distance per Space (px)" 50 5000

header "3. Dead zone" "How far (px) the mouse must move before the gesture starts. Protects plain clicks from accidental gestures."
ask_number DEADZONE "Dead zone (px)" 0 100

header "4. Horizontal direction" "Default: mouse left = fingers left (moves to the Space on the right)."
ask_yesno INVERT "Invert horizontal direction?"

header "5. Vertical gestures" "Up = Mission Control, down = App Exposé."
ask_yesno VERTICAL "Enable up/down gestures?"
if [[ $VERTICAL == y ]]; then
  ask_yesno INVERT_V "Invert vertical direction?"
fi

header "6. Plain click" "A click of the button without movement is passed through (e.g. browser back/forward)."
ask_yesno PASSTHROUGH "Pass plain clicks through?"

# Build the argument list
ARGS=(--button "$BUTTON" --distance "$DISTANCE" --deadzone "$DEADZONE")
[[ $INVERT == y ]]      && ARGS+=(--invert)
[[ $VERTICAL == n ]]    && ARGS+=(--no-vertical)
[[ $VERTICAL == y && $INVERT_V == y ]] && ARGS+=(--invert-vertical)
[[ $PASSTHROUGH == n ]] && ARGS+=(--no-passthrough)

print -- "\n${B}Summary${R}"
print -- "  Button:             MOUSE_$BUTTON"
print -- "  Distance per Space: $DISTANCE px"
print -- "  Dead zone:          $DEADZONE px"
print -- "  Invert horizontal:  $INVERT"
print -- "  Vertical gestures:  $VERTICAL$([[ $VERTICAL == y ]] && print -n " (inverted: $INVERT_V)")"
print -- "  Pass plain clicks:  $PASSTHROUGH"
print -- "  ${D}Arguments: ${ARGS[*]}${R}"

CONFIRM=y
print; ask_yesno CONFIRM "Install with these settings?"
[[ $CONFIRM == n ]] && { print -- "Cancelled — nothing changed."; exit 0; }

mkdir -p "$CONFIG_DIR"
cat > "$CONFIG" <<EOF
BUTTON=$BUTTON
DISTANCE=$DISTANCE
DEADZONE=$DEADZONE
INVERT=$INVERT
INVERT_V=$INVERT_V
VERTICAL=$VERTICAL
PASSTHROUGH=$PASSTHROUGH
EOF

print
./install.sh "${ARGS[@]}"
print -- "\n${G}${B}Done.${R} Settings saved to $CONFIG — run ./setup.sh again to change them."
