#!/usr/bin/env bash
# Write the appcast Sparkle reads to update Heed: two items. The first is the release being made, with the zip's EdDSA signature
# and length (from Sparkle's sign_update) and the release notes as HTML (scripts/release-notes.sh: every release
# since the installed one), for macOS 26 and up. The second is a pinned, final macOS 15 item (LAST_MACOS15_*): Sparkle
# offers each Mac the newest item it can run, so a Mac on macOS 15 stays on that release and is not told about updates it
# cannot run, while a Mac on macOS 26 gets the latest. Heed targets macOS 26 and up from the first release after the pin;
# the pinned item's values are copied from its own published appcast (v0.54.18), never re-signed. The release workflow attaches it to the release, so
# https://github.com/heed-build/heed/releases/latest/download/appcast.xml always names the latest one.
#
#   scripts/appcast.sh <version> <build> <signature> <length> <notes.html> >appcast.xml
#
# <build> is CFBundleVersion (the commit count), which Sparkle compares; <version> is what people see.
set -euo pipefail

# The last release that runs on macOS 15, pinned as the second item. Its values come from the appcast it was released with.
# Set HEED_APPCAST_NO_MACOS15_PIN=1 to leave the item out (a Mac on macOS 15 then finds no update at all).
LAST_MACOS15_VERSION="0.54.18"
LAST_MACOS15_BUILD="543"
LAST_MACOS15_DATE="Wed, 16 Dec 2026 07:03:27 +0000"
LAST_MACOS15_LENGTH="52440751"
LAST_MACOS15_SIGNATURE="+tZcMmAqXsb9Huf2ijqSBQh0RX0uSh068f3AlxjGrPtI2K/UhdTt8sXJG2U8RYekJh4dLtjmGCgxihsXX2TXBw=="
version="${1:?usage: scripts/appcast.sh <version> <build> <signature> <length> <notes.html>}"
build="${2:?build}"
signature="${3:?signature}"
length="${4:?length}"
notes="${5:?notes.html}"
[[ "$build" =~ ^[0-9]+$ ]] || { echo "appcast: build must be a number, got $build" >&2; exit 1; }
[[ "$length" =~ ^[0-9]+$ ]] || { echo "appcast: length must be a number, got $length" >&2; exit 1; }
url="https://github.com/heed-build/heed/releases/download/v$version/Heed-arm64.zip"
date="$(LC_ALL=C date -u '+%a, %d %b %Y %H:%M:%S +0000')"
# The notes go in CDATA; a "]]>" inside them would end it early.
html="$(sed 's/]]>/]]]]><![CDATA[>/g' "$notes")"

pin=""
if [ "${HEED_APPCAST_NO_MACOS15_PIN:-}" != 1 ]; then
  pin="$(cat <<XML
    <item>
      <title>Heed $LAST_MACOS15_VERSION</title>
      <pubDate>$LAST_MACOS15_DATE</pubDate>
      <sparkle:version>$LAST_MACOS15_BUILD</sparkle:version>
      <sparkle:shortVersionString>$LAST_MACOS15_VERSION</sparkle:shortVersionString>
      <sparkle:minimumSystemVersion>15.0</sparkle:minimumSystemVersion>
      <description><![CDATA[Heed $LAST_MACOS15_VERSION is the last release for macOS 15. Later releases need macOS 26.]]></description>
      <enclosure url="https://github.com/heed-build/heed/releases/download/v$LAST_MACOS15_VERSION/Heed-arm64.zip" length="$LAST_MACOS15_LENGTH" type="application/octet-stream" sparkle:edSignature="$LAST_MACOS15_SIGNATURE"/>
    </item>
XML
)"
fi

cat <<XML
<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
  <channel>
    <title>Heed</title>
    <link>https://heed.build/</link>
    <description>New versions of Heed</description>
    <language>en</language>
    <item>
      <title>Heed $version</title>
      <pubDate>$date</pubDate>
      <sparkle:version>$build</sparkle:version>
      <sparkle:shortVersionString>$version</sparkle:shortVersionString>
      <sparkle:minimumSystemVersion>26.0</sparkle:minimumSystemVersion>
      <description><![CDATA[$html]]></description>
      <enclosure url="$url" length="$length" type="application/octet-stream" sparkle:edSignature="$signature"/>
    </item>
${pin:+$pin
}  </channel>
</rss>
XML
