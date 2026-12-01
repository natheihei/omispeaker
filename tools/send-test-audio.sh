#!/usr/bin/env bash
# Sends audio to the Omispeaker app the way PipeWire does: RTP, L16, 48 kHz, stereo,
# paced in real time. Stands in for the Omarchy machine during development.
#
#   tools/send-test-audio.sh <phone-ip> [audio-file] [port]
#
# Without a file it sends a 440 Hz tone; a file is looped. Both run until Ctrl-C.
# Requires ffmpeg. tools/make-test-song.py generates a test track.
set -euo pipefail

host=${1:?usage: $0 <phone-ip> [audio-file] [port]}
file=${2:-}
port=${3:-46000}

if [[ -n $file ]]; then
  input=(-stream_loop -1 -i "$file")
else
  input=(-f lavfi -i "sine=frequency=440:sample_rate=48000")
fi

# Pacing, roughly like PipeWire: resample first, cut into 320-frame chunks (one
# 1280-byte packet, 6.7 ms), then release them in real time with arealtime.
# (-re sends ~0.5 s in a burst at start, and pacing whole decoder frames sends
# ~85 ms bursts; both would show up as latency or underruns in the app.)
exec ffmpeg -hide_banner -loglevel warning -nostdin "${input[@]}" \
  -vn -af "aresample=48000,asetnsamples=n=320:p=0,arealtime" -ac 2 -ar 48000 -acodec pcm_s16be \
  -f rtp -pkt_size 1292 "rtp://${host}:${port}" > /dev/null
