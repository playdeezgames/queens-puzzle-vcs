#!/usr/bin/env bash
# Builds the cartridge, then plays it in the VCS Emulator beside the real game's rules. test.sh [picture folder]
set -euo pipefail
cd "$(dirname "$0")/.."
python3 tools/build.py
# Building the player takes most of the time, so only when something it is made of has changed.
if [ ! -x build/play.bin ] || [ -n "$(find test ../vcs-emulator/vcs ../queens-puzzle-of-splorr/odin -name '*.odin' -newer build/play.bin)" ]; then
  odin build test -collection:vcs=../vcs-emulator -collection:qp=../queens-puzzle-of-splorr -o:speed -out:build/play.bin
fi
# Four seeds side by side; only the first takes pictures.
jobs=
for seed in 1 2 3 4; do
  if [ $seed = 1 ]; then build/play.bin "${WAYS:-4}" $seed "$@" & else build/play.bin "${WAYS:-4}" $seed & fi
  jobs="$jobs $!"
done
bad=0
for job in $jobs; do wait "$job" || bad=1; done
exit $bad
