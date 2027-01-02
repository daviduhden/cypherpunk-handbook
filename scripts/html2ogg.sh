#!/bin/sh

# Copyright (c) 2025-2026, David Uhden Collado
#
# Permission to use, copy, modify, and distribute this software for any
# purpose with or without fee is hereby granted, provided that the above
# copyright notice and this permission notice appear in all copies.
#
# THE SOFTWARE IS PROVIDED "AS IS" AND THE AUTHOR DISCLAIMS ALL
# WARRANTIES WITH REGARD TO THIS SOFTWARE INCLUDING ALL IMPLIED
# WARRANTIES OF MERCHANTABILITY AND FITNESS. IN NO EVENT SHALL THE
# AUTHOR BE LIABLE FOR ANY SPECIAL, DIRECT, INDIRECT, OR CONSEQUENTIAL
# DAMAGES OR ANY DAMAGES WHATSOEVER RESULTING FROM LOSS OF USE, DATA
# OR PROFITS, WHETHER IN AN ACTION OF CONTRACT, NEGLIGENCE OR OTHER
# TORTIOUS ACTION, ARISING OUT OF OR IN CONNECTION WITH THE USE OR
# PERFORMANCE OF THIS SOFTWARE.
# -----------------------------
# POSIX-compatible HTML to OGG speech script
# Uses pandoc, espeak-ng, ffmpeg and core Perl modules
# Usage: html2ogg.sh file.html
# -----------------------------

set -e

require_cmd() {
	if ! command -v "$1" >/dev/null 2>&1; then
		echo "[ERROR] $1 is not installed" >&2
		exit 1
	fi
}

check_dependencies() {
	require_cmd mktemp
	require_cmd perl
	require_cmd pandoc
	require_cmd espeak-ng
	require_cmd ffmpeg
}

parse_args() {
	if [ $# -lt 1 ]; then
		echo "Usage: $0 file.html" >&2
		exit 1
	fi

	# Treat relative names as local paths, even when they start with a dash.
	case "$1" in
	/*) HTML=$1 ;;
	*) HTML="./$1" ;;
	esac
	if [ ! -f "$HTML" ]; then
		echo "[ERROR] File not found: $HTML" >&2
		exit 1
	fi
}

select_language() {
	echo "Which language do you want the text to be read in?"
	echo "1) Spanish (Spain)"
	echo "2) English (United Kingdom)"
	printf "Choose 1 or 2: "
	read -r LANG_OPT

	case "$LANG_OPT" in
	1)
		VOICE="es-es"
		SPEED=140
		;;
	2)
		VOICE="en-gb"
		SPEED=140
		;;
	*)
		echo "[ERROR] Invalid option" >&2
		exit 1
		;;
	esac
}

create_workspace() {
	base=${TMPDIR:-/tmp}
	case "$base" in
	/*) ;;
	*) base="./$base" ;;
	esac
	TMP_DIR=$(mktemp -d "$base/voice-XXXXXXXX") || {
		echo "[ERROR] Could not create temporary directory" >&2
		exit 1
	}
	TMP_WAV=$TMP_DIR/voice.wav
	TMP_OGG=$TMP_DIR/voice.ogg
}

publish_recording() {
	# Copy through an exclusive file handle beside the destination.
	# rename replaces a directory entry without opening the old output.
	perl - "$TMP_OGG" "$OUT" <<'PERL'
use strict;
use warnings;
use File::Basename qw(dirname);
use File::Copy qw(copy);
use File::Temp;

my ( $source, $dest ) = @ARGV;
die "No audio produced\n" unless -s $source;
die "Expected a regular destination\n" if -l $dest || ( -e $dest && !-f $dest );
my $stage = File::Temp->new( DIR => dirname($dest) );
binmode $stage or die "Cannot set binary mode: $!";
copy( $source, $stage ) or die "Cannot stage recording: $!";
my @opened = stat $stage;
close $stage or die "Cannot close recording: $!";
my $path = $stage->filename;
my @named = lstat $path;
die "Recording was replaced\n"
  unless @opened && @named && $opened[0] == $named[0] && $opened[1] == $named[1];
rename $path, $dest or die "Cannot publish recording: $!";
$stage->unlink_on_destroy(0);
PERL
}

convert_html_to_ogg() {
	name=${HTML##*/}
	OUT="${HTML%/*}/${name%.*}.ogg"
	echo "Converting HTML to audio..."
	# Run pandoc as a separate, checked command so a text
	# extraction failure aborts the conversion instead of feeding
	# empty input to espeak-ng (POSIX sh has no pipefail).
	text=$(pandoc -t plain --wrap=none "$HTML")
	printf '%s\n' "$text" |
		espeak-ng -v "$VOICE" -s "$SPEED" \
			-p 50 -w "$TMP_WAV"
	ffmpeg -n -loglevel error -i "$TMP_WAV" \
		-ac 2 -c:a vorbis -q:a 5 \
		-strict -2 "$TMP_OGG"
	publish_recording
	echo "[OK] Audio successfully generated: $OUT"
}

cleanup() {
	if [ -n "${TMP_DIR:-}" ]; then
		rm -f "$TMP_DIR/voice.wav" "$TMP_DIR/voice.ogg"
		rmdir "$TMP_DIR"
	fi
}
TMP_DIR=
trap cleanup EXIT
trap 'exit 1' HUP INT TERM

main() {
	check_dependencies
	parse_args "$@"
	select_language
	create_workspace
	convert_html_to_ogg
}

main "$@"
