#!/bin/sh
set -e
cd /home/claude/preview
cp /home/claude/work/proto/index.html /home/claude/work/proto/app.js .
cp /home/claude/work/proto/index.html /home/claude/work/proto/app.js /mnt/project-files/woods-map-design/prototype/
git add -A
git -c user.name="Claude" -c user.email="noreply@anthropic.com" commit -qm "$1

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"
git -c push.negotiate=true push -q origin prototype-preview 2>&1 | grep -v negotiat || true
git rev-parse --short HEAD
