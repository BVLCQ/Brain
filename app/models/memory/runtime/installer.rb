# The installers the memory runtime downloads (spec/05 §1, P0-05's report, docs/reports/hindsight.md §1 and §4), each
# pinned, fetched through Outbound as `install.runtime` (only to these hosts, only over `https`, every hop listed in the
# egress register), counted while it streams, and checked before anything runs it. A file that differs from its pin
# is deleted and refused: an installer that changed upstream since the version Brain verified is not run, whatever it
# says it is.
#
# - The two scripts are pinned by their SHA-256, as P0-05 measured them.
# - OrbStack's disk image is pinned by its version's address and exact size; its app is then checked by Apple's own
#   signature and Gatekeeper's assessment, signed by OrbStack's team (Memory::Runtime::OrbStack), before it is copied.
class Memory::Runtime::Installer
  # `deadline` is the whole download's, in seconds: each read also has Outbound's own timeout.
  Pin = Data.define(:name, :url, :sha256, :bytes, :limit, :deadline) do
    def initialize(name:, url:, sha256: nil, bytes: nil, limit: bytes, deadline: 120)
      raise ArgumentError, "#{name}: an installer is pinned by its checksum or its exact size" if sha256.nil? && bytes.nil?
      raise ArgumentError, "#{name}: installers come over https" unless URI(url).scheme == "https"

      super(name:, url:, sha256:, bytes:, limit: limit || 1.megabyte, deadline:)
    end

    def host = URI(url).hostname

    def file_name = URI(url).path.split("/").last.presence || "#{name}.sh"
  end

  PINS = [
    Pin.new(name: "orbstack_arm64", url: "https://cdn-updates.orbstack.dev/arm64/OrbStack_v2.2.5_21124_arm64.dmg", bytes: 469_551_453, deadline: 3_600),
    Pin.new(name: "orbstack_amd64", url: "https://cdn-updates.orbstack.dev/amd64/OrbStack_v2.2.5_21124_amd64.dmg", bytes: 508_844_729, deadline: 3_600),
    Pin.new(name: "docker", url: "https://get.docker.com/",
      sha256: "c9e2607b313b7a208027fa225b9d0454e72c9ff4cd0e2c5f7a9edd8eb6a890e4"),
    Pin.new(name: "lm_studio", url: "https://lmstudio.ai/install.sh",
      sha256: "507ba9ae244c42eaa9c49e12c777e9165bf1de87ea2b5b0e3c1df74bf8ad68b7")
  ].index_by(&:name).freeze

  # The pins in force: PINS, which a test replaces with small ones of its own.
  cattr_accessor :pins, default: PINS

  # The hosts `install.runtime` may reach (Outbound::Policy): the pins' own, and no other, so a redirect elsewhere is refused.
  def self.hosts
    pins.values.map(&:host).uniq
  end

  def initialize(directory)
    @directory = Pathname(directory).join("tmp/installers")
  end

  # Downloads the pinned installer, checks it against its pin, and answers its path. Raises Run::Failure with the cause.
  def fetch(name)
    pin = pins.fetch(name.to_s)
    path = @directory.join(pin.file_name)
    @directory.mkpath

    download(pin, path)
    check(pin, path)
    path
  rescue Run::Failure
    FileUtils.rm_f(path) if path
    raise
  end

  # A pinned script's text, checked again in memory once read, so the bytes judged are the bytes a shell gets on its
  # input; the file is gone before it runs.
  def script(name)
    pin = pins.fetch(name.to_s)
    raise ArgumentError, "#{name} is not pinned by its checksum" unless pin.sha256

    text = fetch(name).binread
    remove(name)
    Digest::SHA256.hexdigest(text) == pin.sha256 ? text : raise(Run::Failure, I18n.t("memory.runtime.failures.installer_changed"))
  end

  def remove(name)
    FileUtils.rm_f(@directory.join(pins.fetch(name.to_s).file_name))
  end

  private
    def download(pin, path)
      File.open(path, File::RDWR | File::CREAT | File::TRUNC, 0o600, binmode: true) do |file|
        deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + pin.deadline
        response = Outbound.get("install.runtime", pin.url, payload_class: "none", into: file, limit: pin.limit, deadline:)
        raise Run::Failure, I18n.t("memory.runtime.failures.download_interrupted") unless response.is_a?(Net::HTTPSuccess)

        file.fsync
      end
    rescue Outbound::Refused, Outbound::TooManyRedirects
      raise Run::Failure, I18n.t("memory.runtime.failures.installer_refused")
    rescue Outbound::TooLarge
      raise Run::Failure, I18n.t("memory.runtime.failures.installer_changed")
    rescue Outbound::Overdue, Timeout::Error, SystemCallError, SocketError, IOError, OpenSSL::SSL::SSLError
      raise Run::Failure, I18n.t("memory.runtime.failures.download_interrupted")
    end

    def check(pin, path)
      if pin.bytes && path.size != pin.bytes
        raise Run::Failure, I18n.t(path.size < pin.bytes ? "memory.runtime.failures.download_interrupted" : "memory.runtime.failures.installer_changed")
      elsif pin.sha256 && Digest::SHA256.file(path).hexdigest != pin.sha256
        raise Run::Failure, I18n.t("memory.runtime.failures.installer_changed")
      end
    end
end
