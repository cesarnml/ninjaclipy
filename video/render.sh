#!/bin/bash
# Makes the welcome screen's videos, and the still pictures for Reduce Motion, in ../assets.
set -euo pipefail
cd "$(dirname "$0")"
make() {
  pnpm exec remotion render "$1" "../assets/Welcome$1.mp4" --codec=h264 --crf=20 --muted
  pnpm exec remotion still "$1" "../assets/Welcome$1.png" --frame="$2"
}
make DragAndDrop 106  # on its way over
make Paste 62         # just pasted
