#!/bin/bash
# WSL: release/tab2-24.0-beta3 (one zip for P5110, P5113, P5100, P3110, P3113, P3100) from ~/p5110/variants-out. Never flashes or uploads.
set -euo pipefail
R=/mnt/c/Users/USER/Documents/sgx540-open; V=~/p5110/variants-out; O=$R/release/tab2-24.0-beta3; mkdir -p $O
cp $V/lineage-24.0-tab2-beta3.zip $V/lineage-24.0-tab2-beta3-format-data.zip $R/release/p5110-24.0-beta1/Magisk-v31.1.apk $O/
# INSTALL.md and RELEASE-NOTES.md are written by hand in the release folder (in git)
for f in INSTALL.md RELEASE-NOTES.md; do [ -s $O/$f ] || { echo "$f missing"; exit 1; }; done
cd $O; sha256sum lineage-*.zip *.apk INSTALL.md RELEASE-NOTES.md > SHA256SUMS; sha256sum -c --quiet SHA256SUMS && echo "release/tab2-24.0-beta3 ready"
