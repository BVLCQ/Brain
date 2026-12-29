# A folder of his, by its address on this computer (P7-06b, ADR-0030 item 55). It is read once, by the reader of every package, and copied:
# never run in place, changed or deleted. What is said of one that is no package is that it is none, and nothing of what is in it.
class Extension::Offer::Folder
  Declarative = Brain::Extensions::Declarative

  # As Windows writes a folder of its own disk, and one of WSL's, which the Brain that runs in WSL2 has under other names (N-10).
  DRIVE = %r{\A([A-Za-z]):[\\/]}
  SHARE = /\A\\\\wsl(?:\$|\.localhost)\\[^\\]+(?=\\)/i

  def initialize(text, platform: Brain::Platform.current)
    @wsl = platform.kind == "wsl2"
    @path = judged(address(text.to_s.dup.force_encoding(Encoding::UTF_8)))
  end

  def place = { "from" => "folder", "path" => @path.to_s }
  def commit = nil
  def inside = nil
  def passed = []

  # Whose the files are is not asked, as it is of a package that runs where it is: these are only copied, and Windows' disk has them all
  # as anybody's. One that is a database or a key of Brain's under another name is not opened.
  def texts
    refuse :offer_no_package unless package?

    reach = Original::Drop::Reach.new
    Declarative::Files.read(@path, shipped: true, barred: ->(stat) { reach.own_file?(stat) })
  end

  private
    # The address he typed, in this system's words. The slash at the end goes: with it, a link would be followed.
    def address(text)
      text = text.strip.delete_prefix('"').delete_suffix('"') if text.valid_encoding?
      text = LocalFolder.address(text.valid_encoding? ? here(text) : text) { |reason| refuse(reason == :folder_relative ? :offer_relative : :offer_invalid) }
      text ? text.sub(%r{(?<=.)/(?:\.?/)*\.?\z}, "") : refuse(:offer_blank)
    end

    def here(text)
      if !@wsl then text
      elsif (drive = text[DRIVE, 1]) then "/mnt/#{drive.downcase}/#{text[3..].tr("\\", "/")}"
      elsif SHARE.match?(text) then text.sub(SHARE, "").tr("\\", "/")
      else text
      end
    end

    # The folder itself, no link to one, and in no place Brain does not read, by the name he wrote and by where it is.
    def judged(address)
      refuse_forbidden(File.expand_path(address))
      stat = File.lstat(address)
      refuse :offer_link if stat.symlink?
      refuse :offer_no_folder unless stat.directory?

      real = LocalFolder.real(address)
      refuse :offer_invalid unless real&.valid_encoding? && !real.match?(LocalFolder::UNPRINTABLE)
      refuse_forbidden(real)
      Pathname(real)
    rescue SystemCallError
      refuse :offer_no_folder
    end

    # A draft of his agent's is read where it is, though that is in Brain's data (P7-06d): by its place, asked of both of its names.
    def refuse_forbidden(path)
      return if Extension::Draft.holds?(path)

      reason = ::Repository.forbidden_reason(path, own:) || (:brain if Pathname(path).ascend.any? { |folder| own.any? { File.identical?(folder, it) } })
      refuse :offer_forbidden, why: I18n.t(reason, scope: "repositories.refusals.why") if reason
    end

    # Brain's checkout or app, and its data, the packages' folder and what is beside it.
    def own
      @own ||= [ *::Repository.own_folders, Health::Checks.machine.data_dir, Update.app_dir, Declarative.root, *Declarative.root&.then { |root| root.dirname.glob("#{root.basename}-*") } ]
        .compact.map { Pathname(LocalFolder.real(it) || File.expand_path(it)) }
    end

    def package?
      @path.join(Declarative::Package::MANIFEST).lstat.file?
    rescue SystemCallError
      false
    end

    def refuse(reason, **) = Declarative.refuse(reason, **)
end
