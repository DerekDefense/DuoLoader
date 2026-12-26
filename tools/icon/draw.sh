#!/bin/bash
# Draws the Dock's pictures from the icons beside this, with the tool inside Apple's Icon Composer. Needs a Mac with Xcode.
cd "$(dirname "$0")"; mkdir -p ../../App/Dock
tool=$(find "$(xcode-select -p)/../Applications" -path '*Icon Composer.app*' -name ictool | head -1)
for icon in *.icon; do
	for look in Default Dark; do
		out=../../App/Dock/Dock-${icon%.icon}$([[ $look == Dark ]] && echo -Dark).png
		"$tool" "$PWD/$icon" --export-image --output-file "$PWD/$out" --platform macOS --rendition $look --width 512 --height 512 --scale 1
	done
done
