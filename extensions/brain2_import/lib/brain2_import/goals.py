"""Prints each goal's progress and health as Brain 2's own program works them out (P9-01d, C-07 as amended by Q-111).

Started by Brain as `python3 -I -B goals.py`, in a temporary copy of the instance: `program/` has Brain 2's `brainlib`,
`instance/` the history, the plan and the configuration. It asks the same view model as `brain plan show --json`, as the
import's oracle does (test/import/oracle/dump_state.py). BRAIN_NOW, Brain 2's own variable, says the day.

Two things keep what Brain 2 does inside the copy, and each is tried without the other (program_lock_test.rb):

- the system's own lock, which holds whatever the program calls. On macOS Brain starts this script under it
  (Brain2::Import::Cage); on Linux the script takes it itself (`lock`), before any of Brain 2's code is loaded. With neither
  in force (`locked`) nothing of Brain 2 runs, and the script ends with NO_LOCK;
- `guard`, in Python, which refuses the calls it knows, by the place they would really reach.

It prints codes and numbers, never a title, and nothing that Brain 2 prints itself.
"""
import errno
import json
import os
import signal
import sys

# What the script ends with when the system's lock is not in force (Brain2::Import::Cage::REFUSED).
NO_LOCK = 77

# Past Brain's own deadline: this ends the program when the Brain that started it died and nobody else would.
SECONDS = 180

# --- The system's lock on Linux: Landlock for the places, seccomp for the calls that Landlock does not judge.

# Landlock's rights over files, by its version (linux/landlock.h): what writes, removes or makes; moving between folders came
# in the second, cutting short in the third. The reading ones are left alone.
WRITE_FILE, MAKE_AND_REMOVE, REFER, TRUNCATE = 1 << 1, sum(1 << bit for bit in range(4, 13)), 1 << 13, 1 << 14
CREATE_RULESET, ADD_RULE, RESTRICT_SELF = 444, 445, 446
NO_NEW_PRIVILEGES, SECCOMP, FILTER = 38, 22, 2

# The calls refused whatever their arguments, by each machine's numbers: another program, another process, the network, a signal,
# and what changes a file by no right of Landlock's (its mode, owner, times and attributes; its length, by name).
REFUSED = {
    "x86_64": (0xC000003E, {
        "socket": 41, "fork": 57, "vfork": 58, "execve": 59, "kill": 62, "truncate": 76, "chmod": 90, "fchmod": 91, "chown": 92,
        "fchown": 93, "lchown": 94, "ptrace": 101, "utime": 132, "setxattr": 188, "lsetxattr": 189, "fsetxattr": 190,
        "removexattr": 197, "lremovexattr": 198, "fremovexattr": 199, "tkill": 200, "tgkill": 234, "utimes": 235, "fchownat": 260,
        "futimesat": 261, "fchmodat": 268, "utimensat": 280, "process_vm_writev": 311, "execveat": 322}),
    "aarch64": (0xC00000B7, {
        "setxattr": 5, "lsetxattr": 6, "fsetxattr": 7, "removexattr": 14, "lremovexattr": 15, "fremovexattr": 16, "truncate": 45,
        "fchmod": 52, "fchmodat": 53, "fchownat": 54, "fchown": 55, "utimensat": 88, "ptrace": 117, "kill": 129, "tkill": 130,
        "tgkill": 131, "socket": 198, "execve": 221, "process_vm_writev": 271, "execveat": 281}),
}
# The same on both. A ring makes calls that no filter sees.
REFUSED_EVERYWHERE = {"pidfd_send_signal": 424, "io_uring_setup": 425, "openat2": 437, "fchmodat2": 452, "setxattrat": 463,
                      "removexattrat": 466, "file_setattr": 469}
CLONE, CLONE3, THREAD = {"x86_64": 56, "aarch64": 220}, 435, 0x10000
# The calls that open a file, with which argument has the flags.
OPENS = {"x86_64": ((2, 1), (257, 2)), "aarch64": ((56, 2),)}

LOAD, EQUAL, AT_LEAST, ANY_BIT, AND, ANSWER = 0x20, 0x15, 0x35, 0x45, 0x54, 0x06
ALLOW, REFUSE, KILL = 0x7FFF0000, 0x00050000, 0x80000000


def rules(machine):
    """The filter: `(what, skip when true, skip when false, value)` for each step. It sees numbers, never the text of a path."""
    architecture, calls = REFUSED[machine]
    refuse = (ANSWER, 0, 0, REFUSE | errno.EPERM)
    steps = [(LOAD, 0, 0, 4), (EQUAL, 1, 0, architecture), (ANSWER, 0, 0, KILL), (LOAD, 0, 0, 0)]
    if machine == "x86_64":
        # The same calls by their other numbers (x32).
        steps += [(AT_LEAST, 0, 1, 0x40000000), refuse]
    for number in [*calls.values(), *REFUSED_EVERYWHERE.values()]:
        steps += [(EQUAL, 0, 1, number), refuse]
    # A thread is made by `clone`; a process too. `clone3` hides which, and the C library goes back to `clone` when there is none.
    steps += [(EQUAL, 0, 1, CLONE3), (ANSWER, 0, 0, REFUSE | errno.ENOSYS)]
    steps += [(EQUAL, 0, 4, CLONE[machine]), (LOAD, 0, 0, 16), (ANY_BIT, 1, 0, THREAD), refuse, (ANSWER, 0, 0, ALLOW)]
    # Opened to read and emptied by it: before its third version Landlock let that through.
    for number, flags in OPENS[machine]:
        steps += [(EQUAL, 0, 5, number), (LOAD, 0, 0, 16 + 8 * flags), (AND, 0, 0, os.O_TRUNC | os.O_WRONLY | os.O_RDWR),
                  (EQUAL, 0, 1, os.O_TRUNC), refuse, (ANSWER, 0, 0, ALLOW)]
    return [*steps, (ANSWER, 0, 0, ALLOW)]


def lock(copy):
    """Takes the lock for good, for this process and any thread of it. Raises when this system has not all of it."""
    import ctypes

    class Beneath(ctypes.Structure):
        _pack_ = 1
        _layout_ = "ms"
        _fields_ = [("rights", ctypes.c_uint64), ("folder", ctypes.c_int32)]

    class Step(ctypes.Structure):
        _fields_ = [("code", ctypes.c_uint16), ("true", ctypes.c_uint8), ("false", ctypes.c_uint8), ("value", ctypes.c_uint32)]

    class Filter(ctypes.Structure):
        _fields_ = [("length", ctypes.c_uint16), ("steps", ctypes.POINTER(Step))]

    libc = ctypes.CDLL(None, use_errno=True)

    def ask(call, *args):
        answer = call(*[ctypes.c_long(arg) if isinstance(arg, int) else arg for arg in args])
        if answer < 0:
            raise OSError(ctypes.get_errno(), "the system's lock")
        return answer

    steps = rules(os.uname().machine)
    version = ask(libc.syscall, CREATE_RULESET, None, 0, 1)
    file = WRITE_FILE | (TRUNCATE if version >= 3 else 0)
    everything = file | MAKE_AND_REMOVE | (REFER if version >= 2 else 0)

    ruleset = ask(libc.syscall, CREATE_RULESET, ctypes.byref(ctypes.c_uint64(everything)), 8, 0)
    for place, rights in ((copy, everything), (os.devnull, file)):
        opened = os.open(place, os.O_PATH | os.O_CLOEXEC)
        ask(libc.syscall, ADD_RULE, ruleset, 1, ctypes.byref(Beneath(rights, opened)), 0)
        os.close(opened)

    ask(libc.prctl, NO_NEW_PRIVILEGES, 1, 0, 0, 0)
    ask(libc.syscall, RESTRICT_SELF, ruleset, 0)
    os.close(ruleset)
    program = Filter(len(steps), (Step * len(steps))(*steps))
    ask(libc.prctl, SECCOMP, FILTER, ctypes.byref(program), 0, 0)


def locked(copy):
    """Whether the lock is in force, by trying: Brain's own folder of copies, just outside this one, has to refuse a file."""
    beside = copy + ".probe"
    try:
        os.close(os.open(beside, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600))
    except PermissionError:
        return True
    os.unlink(beside)
    return False


# --- The guard in Python.

WRITES = os.O_WRONLY | os.O_RDWR | os.O_APPEND | os.O_CREAT | os.O_TRUNC
# What changes a name on the disk: where its paths are among its arguments, each with where the folder it is told from is, if the
# event says one. `NAMES` change the name itself; `FILES` what the name leads to, through a link too.
NAMES = {"os.remove": ((0, 1),), "os.rmdir": ((0, 1),), "os.mkdir": ((0, 2),), "os.symlink": ((1, 2),), "os.rename": ((0, 2), (1, 3))}
FILES = {"os.link": ((0, 2), (1, 3)), "os.chmod": ((0, 2),), "os.chown": ((0, 3),), "os.utime": ((0, 3),), "os.truncate": ((0, None),),
         "os.chflags": ((0, None),), "os.setxattr": ((0, None),), "os.removexattr": ((0, None),)}
# Another program, another process or the network. A socket is refused as it is made, before it reaches anything.
REACHES = ("socket.", "subprocess.", "os.system", "os.exec", "os.spawn", "os.posix_spawn", "os.fork", "pty.", "os.kill",
           "signal.pthread_kill", "webbrowser.", "sqlite3.enable_load_extension", "sqlite3.load_extension")
HARMLESS = ("socket.gethostname",)


def refuse(*_args, **_options):
    raise PermissionError("outside the copy")


def guard(copy):
    """Refuses what reaches past the copy, for good. It knows Python's own calls: a library in C is the system's lock to hold."""
    import _posixsubprocess
    import fcntl
    import functools
    import posix
    import sqlite3
    import threading

    def opened(descriptor):
        """Where an open file or folder is."""
        try:
            if hasattr(fcntl, "F_GETPATH"):
                return os.fsdecode(fcntl.fcntl(descriptor, fcntl.F_GETPATH, bytes(1024)).rstrip(b"\0"))
            return os.readlink("/proc/self/fd/%d" % descriptor)
        except OSError:
            refuse()

    def place(path, folder=None):
        """The path as the system will take it: a relative one is told from `folder`, an open one, when the call gives it."""
        if isinstance(path, int):
            return opened(path)
        path = os.fsdecode(path)
        if folder in (None, -1) or os.path.isabs(path):
            return path
        return os.path.join(opened(folder), path)

    def inside(path):
        return path == copy or path.startswith(copy + os.sep)

    def leads_inside(path):
        return inside(os.path.realpath(path))

    def is_inside(path):
        folder, name = os.path.split(path.rstrip(os.sep))
        if name in ("", os.curdir, os.pardir):
            return leads_inside(path)
        return inside(os.path.join(os.path.realpath(folder), name))

    def writes(path, folder=None):
        path = place(path, folder)
        return os.path.realpath(path) == os.devnull or leads_inside(path)

    def look(event, args):
        def paths(table):
            return [place(args[path], None if folder is None else args[folder]) for path, folder in table[event]]

        if event == "open":
            # A number is a file that is open already. `os.open` told from a folder is judged before it comes here.
            allowed = not (args[2] or 0) & WRITES or args[0] is None or isinstance(args[0], int) or \
                getattr(judged_by, "folder", False) or writes(args[0])
        elif event == "sqlite3.connect":
            allowed = args[0] == ":memory:" or not str(args[0]).startswith("file:") and writes(args[0])
        elif event == "sqlite3.connect/handle":
            args[0].set_authorizer(attaches_nothing)
            allowed = True
        elif event in NAMES:
            allowed = all(is_inside(path) for path in paths(NAMES))
        elif event in FILES:
            allowed = all(is_inside(path) and leads_inside(path) for path in paths(FILES))
        else:
            allowed = event in HARMLESS or not event.startswith(REACHES)
        if not allowed:
            refuse()

    def attaches_nothing(action, *_names):
        return sqlite3.SQLITE_DENY if action == sqlite3.SQLITE_ATTACH else sqlite3.SQLITE_OK

    judged_by = threading.local()

    def judged(call, changes):
        """The call, with its path judged first by the folder it is told from: these say nothing of it to the hook."""
        @functools.wraps(call)
        def made(path, *args, dir_fd=None, **options):
            if dir_fd is None:
                return call(path, *args, **options)
            if changes(*args, **options) and not writes(path, dir_fd):
                refuse()
            judged_by.folder = True
            try:
                return call(path, *args, dir_fd=dir_fd, **options)
            finally:
                judged_by.folder = False
        os.supports_dir_fd.add(made)
        return made

    def always_judged(call):
        """The same, for a call that says nothing at all."""
        @functools.wraps(call)
        def made(path, *args, dir_fd=None, **options):
            if not is_inside(place(path, dir_fd)):
                refuse()
            return call(path, *args, dir_fd=dir_fd, **options)
        return made

    calls = {"open": judged(posix.open, lambda flags, *_mode, **_options: flags & WRITES),
             "mkfifo": always_judged(posix.mkfifo), "mknod": always_judged(posix.mknod)}
    for module in (os, posix):
        for name, call in calls.items():
            setattr(module, name, call)
    _posixsubprocess.fork_exec = refuse
    sys.addaudithook(look)


# --- The numbers.

def goals(copy):
    sys.path.insert(0, os.path.join(copy, "program"))
    from pathlib import Path

    from brainlib import config, core, model

    brain = core.Brain(config.load(Path(copy, "instance")))
    return [{"code": goal["id"], "progress": goal["progress"]["pct"], "health": goal["health"]}
            for goal in model.ModelBuilder(brain).build()["goals"]]


def main():
    signal.alarm(SECONDS)
    os.umask(0o077)
    copy = os.path.realpath(os.getcwd())
    # What Brain 2 prints goes nowhere: only the answer reaches Brain.
    answer, nowhere = os.dup(1), os.open(os.devnull, os.O_WRONLY)
    os.dup2(nowhere, 1)
    os.dup2(nowhere, 2)

    try:
        if sys.platform == "linux":
            lock(copy)
        held = locked(copy)
    except Exception:
        held = False
    if not held:
        sys.exit(NO_LOCK)
    guard(copy)

    text = json.dumps(goals(copy))
    with os.fdopen(answer, "w", encoding="utf-8") as out:
        out.write(text)


if __name__ == "__main__":
    main()
