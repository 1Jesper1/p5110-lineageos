#!/bin/bash
# WSL: compile smb136-charger.c for the PC with simulated kernel calls and run the checks. V=1 shows the driver messages.
set -e  # the simulated devm_ calls never free, so no leak check
 D=$(cd "$(dirname "$0")" && pwd); T=$(mktemp -d); trap 'rm -rf "$T"' EXIT; mkdir -p $T/linux/gpio
for h in delay err gpio/consumer i2c interrupt jiffies module of power_supply workqueue; do : > $T/linux/$h.h; done
gcc -Wall -Wno-unused -fsanitize=address,undefined -I$T -I$D -o $T/t $D/test.c && ASAN_OPTIONS=detect_leaks=0 $T/t
