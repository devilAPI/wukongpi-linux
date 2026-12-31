#!/bin/sh
# Bump the pinned kernel version everywhere it is build critical.
#
#   scripts/bump-kernel.sh 6.18.71
#
# The current version is read from `KV ?= v<version>` in the top-level Makefile;
# every build/install default is then rewritten to match. Documentation that
# records what was measured on hardware (docs/VERIFICATION.md, docs/STATUS.md,
# CHANGELOG.md, docs/RECOVERY.md) is deliberately NOT touched — those are
# observations of a specific kernel, not pins. The script prints any remaining
# mentions so the doc update can be made on purpose.
set -eu

NEW="${1:?usage: bump-kernel.sh <version>  (e.g. 6.18.71 or v6.18.71)}"
NEW="${NEW#v}"

case "$NEW" in
	''|*[!0-9.]*|.*|*.|*..*)
		echo "not a version: '$NEW'" >&2
		exit 2
		;;
esac

ROOT=$(cd "$(dirname "$0")/.." && pwd)
cd "$ROOT"

OLD=$(sed -n 's/^KV ?= v//p' Makefile | head -1)
[ -n "$OLD" ] || { echo "cannot read 'KV ?= v<version>' from Makefile" >&2; exit 1; }

if [ "$OLD" = "$NEW" ]; then
	echo "already pinned to $NEW"
	exit 0
fi

# A point-release bump is mechanical; a series move is not. "6.18" is baked into
# artifact and backup names the script does not touch (wukongpi-6.18-kernel.tar.gz,
# zImage.pre-6.18, rollback-6.18.sh, patches/xradio-6.18-*.patch, Makefile clean
# target), and the XR819 driver has to be re-ported to the new mac80211 API by
# hand. Refuse rather than produce a 7.x kernel in a 6.18-named tarball.
if [ "${OLD%.*}" != "${NEW%.*}" ]; then
	echo "refusing a series move: $OLD -> $NEW" >&2
	echo "6.18 is hardcoded in package.sh, install.sh, Makefile and patches/." >&2
	echo "Do docs/PORTING.md first, then update those names by hand:" >&2
	grep -rln '6\.18' --exclude-dir=.git --exclude-dir=linux . | sed 's/^/  /' >&2
	exit 3
fi

# Files where the version is a *pin* or a description of the current build:
# defaults, examples that must follow the pin, and the release-notes template
# that ships with the next release.
FILES="
Makefile
build.sh
package.sh
install.sh
rescue/disable-xradio.sh
.github/workflows/build.yml
.github/workflows/release.yml
.github/workflows/lts-update.yml
docs/CI.md
docs/INSTALL.md
README.md
"

# Files that record what was measured on hardware. They name the kernel that was
# actually tested and must not be rewritten by a version bump; the script lists
# their remaining mentions so the note can be updated on purpose.
RECORDS="
docs/VERIFICATION.md
docs/STATUS.md
docs/RECOVERY.md
CHANGELOG.md
"

OLD_RE=$(printf '%s' "$OLD" | sed 's/\./\\./g')
CHANGED=""

for f in $FILES; do
	[ -f "$f" ] || continue
	grep -q "$OLD_RE" "$f" || continue
	# -i.bak keeps this working on both GNU and BSD sed.
	sed -i.bak "s/$OLD_RE/$NEW/g" "$f"
	rm -f "$f.bak"
	CHANGED="$CHANGED $f"
done

echo ">> kernel pin: $OLD -> $NEW"
for f in $CHANGED; do
	echo "   updated $f"
done

LEFT=$(grep -rn "$OLD_RE" $RECORDS 2>/dev/null || true)

if [ -n "$LEFT" ]; then
	echo ""
	echo ">> still mentioning $OLD (hardware records — update deliberately, not blindly):"
	printf '%s\n' "$LEFT" | sed 's/^/   /'
fi
