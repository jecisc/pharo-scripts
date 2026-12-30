#!/bin/bash
# Run a Smalltalk script in a copy of an image, with a home of its own: run-in-copy.sh <image> <virtual machine> <script.st> <new folder>
# Several of them can run at the same time. The working folder of the script is the new folder, and its output is in output.txt. The last statement of the script must quit: Smalltalk snapshot: false andQuit: true
set -e
image="$(cd "$(dirname "$1")" && pwd)/$(basename "$1")"; machine="$2"; script="$(cat "$3")"
mkdir "$4"; cd "$4"
# The settings of the user build the world menu when the image starts, and fail without these.
resources="$PWD/home/Library/Preferences/pharo/SettingRessources"
mkdir -p "$resources/backgrounds" home/repositories
echo "{ #dir : '$PWD/home/repositories' }" > "$resources/localisation"
cp -c "$image" copy.image 2>/dev/null || cp "$image" copy.image
cp -c "${image%.image}.changes" copy.changes 2>/dev/null || cp "${image%.image}.changes" copy.changes
cp "$(dirname "$image")"/*.sources . 2>/dev/null || true
# The copy starts the servers of the image on the same ports, and would answer calls sent to the image. The script is in a block because it can start with its variables.
stopServers="ZnServer managedServers copy do: [ :server | server stop ]."
HOME="$PWD/home" nice "$machine" --headless copy.image --no-default-preferences eval "$stopServers [ $script
] value" > output.txt 2>&1
