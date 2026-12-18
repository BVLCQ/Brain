"""Starts the local decider (P5-08, Memory::Runtime::Mlx): Hindsight's hs-decide-1-flash on MLX, on loopback.

Brain runs it with the venv's Python in isolated mode, as

    <venv>/bin/python -I serve.py <model folder> <port>

and names the 0600 env file that holds the key in BRAIN_DECIDER_ENV_FILE, and the decider's lock in
BRAIN_DECIDER_LOCK. The key is read here and handed to the server inside this process, as Brain 2's decider_serve.py
did, so it is never in any process's argv.

The lock comes first, before the key and before the model loads: this process holds it for its whole life, and the
system drops it when the process dies. Brain judges whether its decider runs by that lock, never by a pid, and a second
server started beside one that holds it exits here, before it loads a second copy of the model.
"""
import fcntl
import os
import sys
import time

KEY = "BRAIN_DECIDER_API_KEY"

# Brain's probe takes the lock shared for an instant; a start that meets it tries again before it gives up.
LOCK_TRIES = 20
LOCK_PAUSE = 0.05

# Held until the process exits: never closed, so the lock lives as long as the server.
_lock = None


def hold_lock(path):
    global _lock
    descriptor = os.open(path, os.O_RDWR | os.O_CREAT, 0o600)
    for _ in range(LOCK_TRIES):
        try:
            fcntl.flock(descriptor, fcntl.LOCK_EX | fcntl.LOCK_NB)
            _lock = descriptor
            return
        except BlockingIOError:
            time.sleep(LOCK_PAUSE)
    os.close(descriptor)
    raise SystemExit("decider: another decider holds the lock")


def read_key(path):
    with open(path, encoding="utf-8") as env_file:
        for line in env_file:
            name, _, value = line.strip().partition("=")
            if name == KEY and value:
                return value
    raise SystemExit("decider: no key in the env file")


def main():
    model, port = sys.argv[1], sys.argv[2]
    hold_lock(os.environ["BRAIN_DECIDER_LOCK"])
    key = read_key(os.environ["BRAIN_DECIDER_ENV_FILE"])

    from hindsight_decision.mlx_server import main as serve

    serve([model, "--host", "127.0.0.1", "--port", port, "--api-key", key])


if __name__ == "__main__":
    main()
