#!/usr/bin/env bash
# Run inside the unzipped PocketArena folder.
set -e
USER_NAME="jeevitesh75-sys"
REPO="pocket-arena"
git init -b main
git add .
git commit -m "Pocket Arena: initial commit"
if command -v gh >/dev/null 2>&1; then
  gh repo create "$USER_NAME/$REPO" --private --source=. --remote=origin --push
else
  git remote add origin "https://github.com/$USER_NAME/$REPO.git"
  git push -u origin main
fi
echo "Done. Open https://github.com/$USER_NAME/$REPO/actions to watch the build."
