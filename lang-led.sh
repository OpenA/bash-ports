#!/bin/bash

set -euo pipefail

self_path=

show_help() {
	echo "Usage: $(basename "$0") [mode]"
	echo ""
	echo "Modes:"
	echo "  --watch=<prog>,<signal>[,<led>]"
	echo "          watcher: sends SIGRTMIN+<signal> to <prog> when LED changes"
	echo "          (e.g. --watch=waybar,8,capslock)"
	echo "  --unit=<prog>,<signal>[,<led>]"
	echo "          create/update systemd watcher user level unit"
	echo "  --flags=<on>,<off>[,<led>]"
	echo "          prints flag for KB-indicator"
	echo "          first flag = LED on, second = LED off"
	echo "          led defaults to scrolllock"
	echo ""
	echo "Waybar example:"
	echo '  "exec": "~/.config/waybar/lang-led.sh --flags=RU,EN,capslock", "signal": 8'
}

led_state() {
	if grep -qsx 1 /sys/class/leds/*::"${3:-scrolllock}"/brightness;
		then echo $1
		else echo $2
	fi
}

watch_unit() {
	local prog sig_id led unit_name unit_file is_new=1

	IFS=',' read -r prog sig_id led <<< "$1"

	unit_name="$(basename "$prog")-led-watcher.service"
	unit_file="$HOME/.config/systemd/user/$unit_name"

	if [ -f "$unit_file" ];
		then is_new=0
		else mkdir -p -- "$(dirname "$unit_file")"
	fi
	echo "
[Unit]
Description=Keyboard LED watcher (sends signal to program)

[Service]
ExecStart=\"$self_path\" --watch=${prog},${sig_id},${led}
Restart=always
RestartSec=2

[Install]
WantedBy=default.target
" > "$unit_file"
	systemctl --user daemon-reload

	if [ $is_new -eq 1 ]; then
		systemctl --user enable --now "$unit_name"
	else
		systemctl --user enable "$unit_name"
		if systemctl --user is-active --quiet "$unit_name";
			then systemctl --user try-restart "$unit_name"
			else systemctl --user start "$unit_name"
		fi
	fi
}

watch_led() {
	local prog sig_id led v p

	IFS=',' read -r prog sig_id led <<< "$1"

	p=$(led_state 1 0 "$led")
	while sleep 0.2; do
		v=$(led_state 1 0 "$led")
		if [ $v -ne $p ]; then
			p=$v
			pkill -RTMIN+"$sig_id" "$prog" || true
		fi
	done
}

show_flag() {
	local flag_on flag_off led

	IFS=',' read -r flag_on flag_off led <<< "$1"

	led_state "$flag_on" "$flag_off" "$led"
}

case "${1:-}" in
--unit=*) # --unit=waybar,8,capslock
	self_path="$(readlink -f -- "$(command -v -- "$0")")"
	echo "Script location: $self_path" >&2
	read -p "(use it for a systemd unit?) [y/n] " y
	if [ "$y" = 'Y' ] || [ "$y" = 'y' ];
		then watch_unit "${1#--unit=}" || {
			echo "Could not enable systemd unit" >&2
			exit 1
		}
	fi
	;;
--watch=*) # --watch=waybar,8,capslock
	watch_led "${1#--watch=}" ;;
--flags=*) # --flags=🇷🇺,🇺🇸,capslock
	show_flag "${1#--flags=}" ;;
-h | --help)
	show_help >&2 ;;
*) # wrong argument
	show_help >&2
	exit 1
	;;
esac
