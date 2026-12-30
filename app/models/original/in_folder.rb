# An original's file in the originals' folder (P-05, Original::Browsable), and "Mostrar na pasta" (O-08: the same label
# on every system; spec/04 §4): the file shown selected in the system's file manager, and nothing else. The reveal is
# inert (Brain 2 #213, #218, #245). Brain hands the system one fixed command with the file's path as its one argument,
# through no shell, so nothing in a name can become a command. It never opens the file, never an IDE, and never shows a
# file that runs (a script, an app, an installer, a shortcut): a file manager may launch what it is handed, so that is
# refused, and Baixar gives a copy instead.
#
# A file that is not where Brain stored it, renamed or moved by hand, is missing (Original.missing_files), and so is a
# link left in its place, which Brain does not follow to wherever it points.
class Original::InFolder
  # The names a system runs rather than shows, on macOS, Linux and Windows.
  EXECUTABLE_EXTENSIONS = %w[
    .app .command .tool .terminal .workflow .action .scpt .applescript .pkg .mpkg .dmg .webloc .inetloc .fileloc
    .sh .bash .zsh .fish .csh .ksh .py .rb .pl .php .js .mjs .jar .jnlp .run .bin .appimage .desktop .deb .rpm .snap
    .flatpak .exe .com .bat .cmd .ps1 .vb .vbs .vbe .jse .wsf .wsh .msi .msp .msc .scr .pif .lnk .url .scf .reg .hta
    .cpl .inf .chm .appref-ms .application .settingcontent-ms
  ].freeze

  # A Windows drive mounted into WSL (DrvFs, /mnt/c): every file on it reads as executable (0777), so there only the
  # name tells.
  DRVFS = %r{\A/mnt/([a-z])/}

  # The system's own file manager is launched detached, with no input or output, so a reveal never waits on it.
  class_attribute :launcher, default: ->(command) {
    Process.detach(Process.spawn(surroundings, *command, in: File::NULL, out: File::NULL, err: File::NULL, pgroup: true, close_others: true))
  }

  # The login service's PATH has no folder of Windows, where WSL2's file manager is. A demo's has no opener on purpose
  # (Brain::Demo::Environment).
  def self.surroundings = Demo.inside? ? {} : { "PATH" => "#{ENV["PATH"]}:/mnt/c/Windows" }

  attr_reader :original

  def initialize(original, platform: Brain::Platform.current)
    @original, @platform = original, platform
  end

  def missing?
    original.file_missing? || link? || !inside?
  end

  def executable?
    EXECUTABLE_EXTENSIONS.include?(File.extname(path).downcase) || (!drvfs? && File.file?(path) && File.executable?(path))
  end

  # Whether the file sits on a Windows drive WSL mounted, where the mode bits say nothing.
  def drvfs?
    @platform.kind == "wsl2" && path.match?(DRVFS)
  end

  # Why the file cannot be shown (`missing`, `executable`), or nil when it can.
  def refusal
    if missing?
      :missing
    elsif executable?
      :executable
    end
  end

  # Shows the file in its folder; a refusal raises, worded for the owner.
  def reveal
    Demo.refuse_inside
    if (reason = refusal)
      raise Brain::Error::Validation.new(I18n.t(reason, scope: "originals.in_folder", code: original.code), field: "file")
    end

    launcher.call(command)
  rescue SystemCallError
    raise Brain::Error::Validation.new(I18n.t("originals.in_folder.unavailable", code: original.code), field: "file")
  end

  # What the system runs, an argument list with no shell. Finder and Explorer select the file in its folder; Linux's
  # opener has no way to select one, and opens what it is given, so it gets the folder, never the file. Selecting it
  # through the file manager's D-Bus ShowItems is left for later (the P2-09 checklist).
  def command
    case @platform.kind
    when "apple_silicon", "intel_mac" then [ "open", "-R", path ]
    when "wsl2" then [ "explorer.exe", "/select,#{windows_path}" ]
    else [ "xdg-open", File.dirname(path) ]
    end
  end

  # Where the file is on disk; the Disk service refuses a key that would leave its root.
  def path
    @path ||= original.file.service.path_for(original.file.key)
  end

  private
    def link?
      File.symlink?(path)
    end

    def inside?
      File.realpath(path).start_with?(File.join(File.realpath(original.file.service.root), ""))
    rescue SystemCallError
      false
    end

    # Explorer reads Windows paths: a drive mounted at /mnt/c is C:\, and the rest of Linux is the distribution's share,
    # whose name WSL sets in every process it starts.
    def windows_path
      if (drive = path[DRVFS, 1])
        "#{drive.upcase}:\\#{path.delete_prefix("/mnt/#{drive}/").tr("/", "\\")}"
      else
        "\\\\wsl.localhost\\#{ENV.fetch("WSL_DISTRO_NAME", "Ubuntu")}#{path.tr("/", "\\")}"
      end
    end
end
