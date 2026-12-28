# The system's own lock around Brain 2's program (P9-01d, spec/09 §3), which holds whatever that program calls: it writes in the copy
# alone, opens no connection, starts no other program and signals nobody. On macOS it is `sandbox-exec`, here. On Linux it is the
# kernel's, and the script takes it itself before it loads anything of Brain 2 (extensions/brain2_import/lib/brain2_import/goals.py).
# The script tries it first and gives up when it does not hold, so where a computer has neither, nothing of Brain 2 runs.
class Brain2::Import::Cage
  PROGRAM = "/usr/bin/sandbox-exec"
  # The paths come beside it (`-D`) and are never part of its text. Asking another program of the computer to act counts as acting.
  PROFILE = <<~SCHEME
    (version 1)
    (allow default)
    (deny file-write*)
    (allow file-write* (subpath (param "COPY")) (literal "/dev/null"))
    (deny network*)
    (deny mach-lookup)
    (deny appleevent-send)
    (deny process-fork)
    (deny process-exec*)
    (allow process-exec (literal (param "PYTHON")) (literal (param "PYTHON_APP")))
    (deny signal)
    (allow signal (target self))
  SCHEME
  # What the script ends with when nothing holds it, and `sandbox-exec` when it cannot take the profile or start under it.
  REFUSED = [ 77, 64, 65, 71 ].freeze

  class_attribute :program, default: PROGRAM

  # What comes before the Python's own command, or nil when this Mac has no such program.
  def self.around(python, copy)
    return [] if Brain::Platform.current.kind.in?(%w[ linux wsl2 ])
    return unless Brain2::Import::Comparison.machine.executable?(program)

    python = Pathname(python).realpath
    # The Python of Homebrew and python.org is a small program that starts this one in its place.
    app = python.dirname.dirname.join("Resources/Python.app/Contents/MacOS/Python")
    [ program, "-D", "COPY=#{Pathname(copy).realpath}", "-D", "PYTHON=#{python}", "-D", "PYTHON_APP=#{app}", "-p", PROFILE ]
  end
end
