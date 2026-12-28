#!/usr/bin/env python3
"""Play USI matches against the game's AI, on this PC or on the phone.

A debugging and evaluation helper; docs/usi-engine.md has the setup.

  usi_match.py engine            the engine on the phone, over `adb shell`
  usi_match.py app               the character chosen in the running app
                                 (debug build with the debug link on)

The PC side is native/usi_engine unless --pc names another USI engine.
"""
import argparse
import atexit
import shlex
import socket
import statistics
import subprocess
import sys
import time
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent
PC_ENGINE = REPO / "native/usi_engine/target/release/seishin_usi"
PHONE_ENGINE = "cd /data/local/tmp/usi && ./seishin_usi"
PORT = 47200


class Usi:
    """A USI engine behind a pipe; `adb shell` looks the same."""

    def __init__(self, cmd, options=()):
        self.p = subprocess.Popen(cmd, stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True, bufsize=1)
        self.send("usi")
        self.until("usiok")
        for name, value in options:
            self.send(f"setoption name {name} value {value}")
        self.send("isready")
        self.until("readyok")
        self.send("usinewgame")

    def send(self, line):
        self.p.stdin.write(line + "\n")

    def until(self, word):
        lines = []
        for line in self.p.stdout:
            lines.append(line.strip())
            if lines[-1].startswith(word):
                return lines
        sys.exit("engine stopped: " + " / ".join(lines[-3:]))

    def play(self, moves, go):
        """Returns (move, nodes, seconds)."""
        self.send("position startpos" + (" moves " + " ".join(moves) if moves else ""))
        t = time.time()
        self.send(go)
        lines = self.until("bestmove")
        nodes = 0
        for line in lines:
            words = line.split()
            if words[0] == "info" and "nodes" in words:
                nodes = int(words[words.index("nodes") + 1])
        return lines[-1].split()[1], nodes, time.time() - t

    def quit(self):
        self.send("quit")
        self.p.wait(10)


def repeats(moves):
    """The same cycle three times in a row brings a position up for the
    fourth time. USI engines leave noticing that to whoever runs the match."""
    return any(len(moves) >= 3 * n and moves[-n:] == moves[-2 * n:-n] == moves[-3 * n:-2 * n]
               for n in range(4, 17, 2))


def summary(name, times, nodes=()):
    if not times:
        return
    line = f"{name}: {len(times)} moves, median {statistics.median(times):.1f} s, max {max(times):.1f} s"
    if any(nodes):
        # Median of the moves: near a repetition or a mate many playouts skip
        # the network, and a plain average then makes the device look fast.
        per_move = [1000 * t / n for t, n in zip(times, nodes) if n]
        line += f", {statistics.median(per_move):.0f} ms per playout"
    print(line)


def match_engine(pc, args):
    phone = Usi(["adb", "shell", "-T", PHONE_ENGINE], args.phone_option)
    moves, times, nodes = [], [], []
    result = f"stopped after {args.max_moves} moves"
    while len(moves) < args.max_moves:
        on_phone = len(moves) % 2 == (0 if args.phone_first else 1)
        move, n, secs = phone.play(moves, args.phone_go) if on_phone else pc.play(moves, args.pc_go)
        if on_phone:
            times.append(secs)
            nodes.append(n)
        side = "phone" if on_phone else "PC"
        if move in ("resign", "win"):
            result = f"{side} {'has no move or resigns' if move == 'resign' else 'declares a win'}"
            break
        moves.append(move)
        print(f"{len(moves):3} {side:5} {move:6} {secs:5.1f} s", flush=True)
        if repeats(moves):
            result = "repetition (千日手)"
            break
    phone.quit()
    print("moves:", " ".join(moves))
    print("result:", result)
    summary("phone", times, nodes)


def match_app(pc, args):
    if not args.local:
        subprocess.run(["adb", "forward", f"tcp:{PORT}", f"tcp:{PORT}"], check=True, stdout=subprocess.DEVNULL)
        # Left open, it would catch a later --local run.
        atexit.register(subprocess.run, ["adb", "forward", "--remove", f"tcp:{PORT}"])
    sock = socket.create_connection(("127.0.0.1", PORT), timeout=args.timeout)
    lines = sock.makefile("r", encoding="utf-8")

    def send(line):
        sock.sendall((line + "\n").encode())

    moves, times = [], []
    result = f"stopped after {args.max_moves} moves"
    my_turn = False
    sent_at = time.time()
    lines.readline()  # the greeting describes whatever was on the board
    send("new")
    while len(moves) < args.max_moves:
        words = lines.readline().split()
        if not words:
            sys.exit("the app closed the connection")
        if words[0] == "state":
            my_turn = words[2] == "human" and int(words[1]) == 0
        elif words[0] == "moved":
            if int(words[1]) != len(moves) + 1:
                sys.exit(f"out of step: {words}")
            moves.append(words[3])
            my_turn = words[2] == "ai"
            if my_turn:
                times.append(time.time() - sent_at)
            secs = f"{times[-1]:5.1f} s" if my_turn else ""
            print(f"{len(moves):3} {words[2]:5} {words[3]:6} {secs}", flush=True)
            sent_at = time.time()
        elif words[0] == "gameover":
            result = " ".join(words[1:])
            break
        elif words[0] in ("error", "undone"):
            sys.exit("app: " + " ".join(words))
        if my_turn:
            my_turn = False
            move = pc.play(moves, args.pc_go)[0]
            if move == "win":
                result = "PC could declare a win (入玉)"
                break
            if move == "resign":
                continue  # mated: the app reports the end of the game
            sent_at = time.time()
            send("move " + move)
    print("moves:", " ".join(moves))
    print("result:", result)
    summary("app", times)


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("target", choices=["engine", "app"])
    ap.add_argument("--pc", default=str(PC_ENGINE), help="USI engine command for the PC side")
    ap.add_argument("--pc-go", default="go nodes 128", help="USI go command for the PC side")
    ap.add_argument("--phone-go", default="go movetime 3000")
    ap.add_argument("--phone-first", action="store_true", help="the phone plays 先手 (engine only)")
    ap.add_argument("--max-moves", type=int, default=320)
    ap.add_argument("--timeout", type=float, default=60, help="seconds to wait for the app")
    ap.add_argument("--local", action="store_true", help="the app runs on this PC, not on the phone")
    option = {"nargs": 2, "action": "append", "default": [], "metavar": ("NAME", "VALUE")}
    ap.add_argument("--pc-option", **option)
    ap.add_argument("--phone-option", **option)
    args = ap.parse_args()
    pc = Usi(shlex.split(args.pc), args.pc_option)
    (match_engine if args.target == "engine" else match_app)(pc, args)
    pc.quit()


if __name__ == "__main__":
    main()
