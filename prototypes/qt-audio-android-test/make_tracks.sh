#!/usr/bin/env bash
# Writes the audio test's tracks with ffmpeg: one short track in every format Album Drive plays
# (library.EXTENSIONS: .mp3 .flac .ogg .opus .m4a .aac .wav .aif .aiff .wma), and one long track for the
# background playback test, plus a short click.wav for the sound effect check. Each track is a quiet tone with a one-second beep pattern, so a listener can hear gaps.
#   make_tracks.sh <output folder>
set -eu
output_folder="${1:?usage: make_tracks.sh <output folder>}"
mkdir -p "$output_folder"
short_seconds=12
long_seconds=300         # five minutes: long enough to turn the screen off and wait
sample_rate=44100
tone_hz=440
# A 440 Hz tone at a gentle level, made audible once a second, so gaps and stalls stand out.
tone="sine=frequency=${tone_hz}:sample_rate=${sample_rate}"
pulse="volume='0.25*lt(mod(t,1),0.5)':eval=frame"

encode() {  # encode <seconds> <file> <ffmpeg codec options...>
	local seconds="$1" file="$2"
	shift 2
	ffmpeg -hide_banner -loglevel error -y -f lavfi -i "${tone}:duration=${seconds}" -af "$pulse" -ac 2 "$@" \
		-metadata title="$(basename "$file")" -metadata artist="Audio test" -metadata album="Audio test" \
		"$output_folder/$file"
}

encode "$short_seconds" format-mp3.mp3   -c:a libmp3lame -b:a 192k
encode "$short_seconds" format-flac.flac -c:a flac
encode "$short_seconds" format-ogg.ogg   -c:a libvorbis -q:a 5
encode "$short_seconds" format-opus.opus -c:a libopus -b:a 128k
encode "$short_seconds" format-m4a.m4a   -c:a aac -b:a 192k
encode "$short_seconds" format-aac.aac   -c:a aac -b:a 192k
encode "$short_seconds" format-wav.wav   -c:a pcm_s16le
encode "$short_seconds" format-aif.aif   -c:a pcm_s16be -f aiff
encode "$short_seconds" format-aiff.aiff -c:a pcm_s16be
encode "$short_seconds" format-wma.wma   -c:a wmav2 -b:a 192k
encode "$long_seconds"  background-long.flac -c:a flac
# The QSoundEffect click (QSoundEffect plays uncompressed WAV): 40 ms of a higher tone, faded out.
click_seconds=0.04
click_hz=1760
ffmpeg -hide_banner -loglevel error -y -f lavfi -i "sine=frequency=${click_hz}:sample_rate=${sample_rate}:duration=${click_seconds}" \
	-af "afade=t=out:st=0:d=${click_seconds}" -ac 2 -c:a pcm_s16le "$output_folder/click.wav"
ls -la "$output_folder"
