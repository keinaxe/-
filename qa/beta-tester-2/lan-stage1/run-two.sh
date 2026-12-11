#!/bin/bash
set -e
source /home/user/envwine.sh
ip link set lo up
ip link add b2lan0 type veth peer name b2lan1
ip addr add 10.77.0.1/24 dev b2lan0
ip link set b2lan0 up
ip link set b2lan1 up
ip -brief addr > /home/user/lan-b2/network.txt
ip route >> /home/user/lan-b2/network.txt
(cd '/home/user/game-files/WarCraft III - 1.26'; DISPLAY=:95 WINEPREFIX=/home/user/wineprefix-b2 "$WINELOADER" war3.exe -window -opengl > /home/user/lan-b2/client-a.log 2>&1) &
A=$!
(cd /home/user/lan-b2/game-b; DISPLAY=:96 WINEPREFIX=/home/user/lan-b2/prefix-b "$WINELOADER" war3.exe -window -opengl > /home/user/lan-b2/client-b.log 2>&1) &
B=$!
echo "Client A=$A client B=$B namespace=$$"
wait
