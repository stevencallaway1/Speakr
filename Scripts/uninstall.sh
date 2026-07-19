#!/bin/bash
# Removes all data Speakr stores on this Mac. Run after quitting the app.
# (Also delete Speakr.app itself from wherever you installed it.)
set -e
echo "Removing Speakr data…"
rm -rf "$HOME/Library/Application Support/Speakr"
defaults delete com.speakr.app 2>/dev/null || true
echo "Done. You can now delete Speakr.app to finish uninstalling."
echo "If you enabled Launch at Login, remove Speakr under System Settings → General → Login Items."
