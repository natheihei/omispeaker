#!/usr/bin/env python3
"""Forwards UDP packets with simulated Wi-Fi trouble: loss, jitter, reordering
and occasional delay spikes. For testing the app's buffer on a perfect network.

    tools/impair-relay.py <listen-port> <dest-host> <dest-port>
                          [--loss 0.01] [--jitter-ms 20] [--spike-ms 80] [--spike-rate 0.005]

Example (send to the relay, which forwards to the phone):
    tools/impair-relay.py 46100 192.168.1.50 46000 &
    tools/send-test-audio.sh 127.0.0.1 tools/test-song.wav 46100
"""
import argparse
import heapq
import random
import socket
import time

parser = argparse.ArgumentParser()
parser.add_argument("listen_port", type=int)
parser.add_argument("dest_host")
parser.add_argument("dest_port", type=int)
parser.add_argument("--loss", type=float, default=0.01, help="fraction of packets dropped")
parser.add_argument("--jitter-ms", type=float, default=20, help="extra delay, uniform 0..N ms")
parser.add_argument("--spike-ms", type=float, default=80, help="extra delay of a spike")
parser.add_argument("--spike-rate", type=float, default=0.005, help="fraction of packets that spike")
parser.add_argument("--seed", type=int, default=1)
args = parser.parse_args()

rng = random.Random(args.seed)
rx = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
rx.bind(("0.0.0.0", args.listen_port))
rx.setblocking(False)
tx = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
dest = (args.dest_host, args.dest_port)

queue = []  # (send_at, seq, data)
seq = received = dropped = 0
while True:
    now = time.monotonic()
    while queue and queue[0][0] <= now:
        tx.sendto(heapq.heappop(queue)[2], dest)
    timeout = max(0.0, queue[0][0] - now) if queue else 0.05
    try:
        rx.settimeout(min(timeout, 0.05))
        data = rx.recv(65536)
    except (BlockingIOError, socket.timeout):
        continue
    received += 1
    if rng.random() < args.loss:
        dropped += 1
        continue
    delay = rng.uniform(0, args.jitter_ms)
    if rng.random() < args.spike_rate:
        delay += args.spike_ms
    seq += 1
    heapq.heappush(queue, (time.monotonic() + delay / 1000, seq, data))
    if received % 1000 == 0:
        print(f"relayed {received - dropped}/{received} packets", flush=True)
