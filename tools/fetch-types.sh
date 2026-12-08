#!/bin/sh
# Fetches the WoW API type annotations (Ketho/vscode-wow-api, MIT) into
# .types/ for lua-language-server; .luarc.json points at them.
# Run from the repository: sh tools/fetch-types.sh
set -e
if [ -d .types/wow-api/.git ]; then
    git -C .types/wow-api pull --ff-only
else
    mkdir -p .types
    git clone --depth 1 https://github.com/Ketho/vscode-wow-api.git .types/wow-api
fi
