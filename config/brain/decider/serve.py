"""Starts the local decider (P5-08, Memory::Runtime::Mlx): Hindsight's hs-decide-1-flash on MLX, on loopback.

Brain runs it with the venv's Python in isolated mode, as

    <venv>/bin/python -I serve.py <model folder> <port>

and names the 0600 env file that holds the key in BRAIN_DECIDER_ENV_FILE. The key is read here and handed to the
server inside this process, as Brain 2's decider_serve.py did, so it is never in any process's argv.
"""
import os
import sys

KEY = "BRAIN_DECIDER_API_KEY"


def read_key(path):
    with open(path, encoding="utf-8") as env_file:
        for line in env_file:
            name, _, value = line.strip().partition("=")
            if name == KEY and value:
                return value
    raise SystemExit("decider: no key in the env file")


def main():
    model, port = sys.argv[1], sys.argv[2]
    key = read_key(os.environ["BRAIN_DECIDER_ENV_FILE"])

    from hindsight_decision.mlx_server import main as serve

    serve([model, "--host", "127.0.0.1", "--port", port, "--api-key", key])


if __name__ == "__main__":
    main()
