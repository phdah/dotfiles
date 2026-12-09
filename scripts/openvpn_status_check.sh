#!/bin/bash

# Mirrors the CloudConnexa VPN state to an i3status read_file sentinel (missing file = disconnected).
SENTINEL="/tmp/openvpn3-status"

if [ -f "$HOME/.envvar" ]; then
    # shellcheck disable=SC1090
    source "$HOME/.envvar"
fi

if [ "${I3_WORKSTATION_STATUS:-1}" = "0" ]; then
    : > "$SENTINEL"
    exit 0
fi

if openvpn3 sessions-list 2>/dev/null | grep -A2 "Config name: CloudConnexa" | grep -q "Client connected"; then
    echo "VPN: yes" > "$SENTINEL"
else
    rm -f "$SENTINEL"
fi
