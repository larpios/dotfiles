#!/usr/bin/env bash

BIN_PATH=/usr/local/bin/kanata
CFG_PATH=/etc/kanata/kanata.kbd
PLIST_PATH=/Library/LaunchDaemons/dev.kanata.kanata.plist

KANATA_PATH=$(which kanata)

if [ "$KANATA_PATH" = "" ]; then
    echo "Install kanata first" >&2
    return 1
fi

install() {
    sudo cp ./kanata.plist $PLIST_PATH
    sudo chown root:wheel $PLIST_PATH
    sudo launchctl bootstrap system $PLIST_PATH
    sudo cp "$KANATA_PATH" $BIN_PATH
    sudo mkdir -p "$(basename $CFG_PATH)"
    sudo cp ./kanata.kbd $CFG_PATH
}

uninstall() {
    sudo launchctl bootout system/dev.kanata.kanata
    sudo rm $PLIST_PATH
}

install
