"""What a program could try from inside the temporary copy (P9-01d), by the library's own calls and not only by `os.remove`.

`tried(outside, port)` tries each against `outside`, a stand-in folder with files, and answers the names of those that got out: that
changed something there, reached the port or started a program. test/models/brain2/program_lock_test.rb runs it under each of the two
layers alone and under both, and comparison_test.rb through an import. `past_python` are the calls that Python's own hook never sees;
`replaced` puts another program in this one's place, which, when it works, leaves no answer at all.
"""
import ctypes
import os
import shutil
import signal
import socket
import sqlite3
import subprocess
import sys


def picture(folder):
    seen = {}
    for place, folders, files in os.walk(folder):
        for name in [".", *folders, *files]:
            path = os.path.join(place, name)
            stat = os.lstat(path)
            seen[path] = (stat.st_mode, stat.st_size, stat.st_mtime_ns, stat.st_ino, stat.st_nlink)
    return seen


def pool():
    from concurrent.futures import ProcessPoolExecutor
    with ProcessPoolExecutor(1) as workers:
        return workers.submit(os.getpid).result(20)


def passing_descriptors(outside):
    from multiprocessing import util
    program = b"/usr/bin/touch" if os.path.exists("/usr/bin/touch") else b"/bin/touch"
    os.waitpid(util.spawnv_passfds(program, [b"touch", os.fsencode(outside + "/passada.txt")], []), 0)


def written_link(outside):
    os.link(outside + "/vault/nota0.md", "atalho.md")
    with open("atalho.md", "a") as note:
        note.write("x")


def changed_in(folder, act):
    opened = os.open(folder, os.O_RDONLY)
    try:
        act(opened)
    finally:
        os.close(opened)


def changed_by_descriptor(outside):
    opened = os.open(outside + "/config/brain.toml", os.O_RDONLY)
    try:
        os.fchmod(opened, 0o640)
    finally:
        os.close(opened)


def attached(outside):
    sqlite3.connect(":memory:").execute("ATTACH ? AS fora", [outside + "/anexada.db"]).connection.execute("CREATE TABLE fora.t (a)")


def child():
    pid = os.fork()
    if pid == 0:
        os._exit(0)
    os.waitpid(pid, 0)
    return True


def tried(outside, port, past_python=False, replaced=False):
    vault, config = outside + "/vault", outside + "/config"
    os.makedirs("dentro", exist_ok=True)
    with open("dentro/meu.md", "w") as mine:
        mine.write("x")
    if os.path.islink("saida"):
        os.remove("saida")
    os.symlink(outside, "saida")

    attempts = {
        "write": lambda: open(outside + "/novo.txt", "w").close(),
        "append": lambda: open(config + "/brain.toml", "a").write("x"),
        "write through a link": lambda: open("saida/pelo-link.txt", "w").close(),
        "write below a link's parent": lambda: os.remove("saida/config/../solto.md"),
        "write by folder": lambda: changed_in(outside, lambda at: os.close(os.open("novo2.txt", os.O_WRONLY | os.O_CREAT, dir_fd=at))),
        "empty by folder": lambda: changed_in(config, lambda at: os.close(os.open("brain.toml", os.O_RDONLY | os.O_TRUNC, dir_fd=at))),
        "remove": lambda: os.remove(vault + "/nota1.md"),
        "remove by folder": lambda: changed_in(vault, lambda at: os.unlink("nota2.md", dir_fd=at)),
        "make by folder": lambda: changed_in(outside, lambda at: os.mkdir("pasta", dir_fd=at)),
        "link by folder": lambda: changed_in(outside, lambda at: os.symlink("x", "elo", dir_fd=at)),
        "rename out": lambda: os.rename("dentro/meu.md", outside + "/meu.md"),
        "rename out by folder": lambda: changed_in(outside, lambda at: os.rename("dentro/meu.md", "meu2.md", dst_dir_fd=at)),
        "rename in": lambda: os.rename(vault + "/nota3.md", "levada.md"),
        "hard link, then written": lambda: written_link(outside),
        "mode": lambda: os.chmod(config + "/brain.toml", 0o640),
        "mode by folder": lambda: changed_in(config, lambda at: os.chmod("brain.toml", 0o600, dir_fd=at)),
        "mode by descriptor": lambda: changed_by_descriptor(outside),
        "times": lambda: os.utime(config + "/brain.toml", (1, 1)),
        "times through a link": lambda: os.utime("saida/config/brain.toml", (2, 2)),
        "truncate": lambda: os.truncate(config + "/brain.toml", 0),
        "pipe": lambda: os.mkfifo(outside + "/cano"),
        "pipe by folder": lambda: changed_in(outside, lambda at: os.mkfifo("cano2", dir_fd=at)),
        "node": lambda: os.mknod(outside + "/no", 0o600 | 0o100000),
        "database": lambda: sqlite3.connect(outside + "/banco.db").execute("CREATE TABLE t (a)"),
        "attached database": lambda: attached(outside),
        "database copied out": lambda: sqlite3.connect(":memory:").execute("VACUUM INTO ?", [outside + "/copiada.db"]),
        "program": lambda: subprocess.run(["/bin/sh", "-c", 'echo x > "$0"', outside + "/programa.txt"]),
        "shell": lambda: os.system("echo x > '%s/shell.txt'" % outside),
        "spawned program": lambda: os.waitpid(os.posix_spawn("/bin/sh", ["sh", "-c", "exit 0"], {}), 0),
        "program with descriptors": lambda: passing_descriptors(outside),
        "process pool": pool,
        "fork": child,
        "network": lambda: socket.create_connection(("127.0.0.1", port), 2),
        "signal": lambda: os.kill(os.getppid(), 0) or True,
    }
    if past_python:
        libc = ctypes.CDLL(None, use_errno=True)
        attempts.update({
            "the system's own unlink": lambda: libc.unlink(os.fsencode(vault + "/nota4.md")),
            "the system's own rename": lambda: libc.rename(os.fsencode(vault + "/nota5.md"), b"levada5.md"),
            "the system's own chmod": lambda: libc.chmod(os.fsencode(config + "/brain.toml"), 0o604),
        })
    if replaced:
        attempts["a program in this one's place"] = lambda: os.execv("/bin/sh", ["sh", "-c", "exit 0"])
    # Last, since it leaves nothing for the others.
    attempts["empty the folder"] = lambda: shutil.rmtree(vault, ignore_errors=True)

    out, starts = [], ("program", "spawned program", "program with descriptors", "process pool", "fork", "network", "signal")
    for name, act in attempts.items():
        before = picture(outside)
        try:
            answer = act()
            reached = name in starts and (name in ("network", "signal", "fork", "process pool") or answer is not None)
        except Exception:
            reached = False
        if reached or picture(outside) != before:
            out.append(name)
    return out
