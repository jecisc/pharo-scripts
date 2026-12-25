#!/bin/bash
# Run a Smalltalk script in a copy of an image, with an empty home: run-in-copy.sh <image> <virtual machine> <script.st> <new folder>
# Several of them can run at the same time. The working folder of the script is the new folder, and its output is in output.txt. The last statement of the script must quit: Smalltalk snapshot: false andQuit: true
set -e
image="$(cd "$(dirname "$1")" && pwd)/$(basename "$1")"; machine="$2"; script="$(cat "$3")"
mkdir "$4"; cd "$4"; mkdir home
cp -c "$image" copy.image 2>/dev/null || cp "$image" copy.image
cp -c "${image%.image}.changes" copy.changes 2>/dev/null || cp "${image%.image}.changes" copy.changes
cp "$(dirname "$image")"/*.sources . 2>/dev/null || true
HOME="$PWD/home" nice "$machine" --headless copy.image --no-default-preferences eval "$script" > output.txt 2>&1
