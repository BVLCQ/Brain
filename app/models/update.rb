# Updates (B-08, B-15, spec/08 §5): the release feed is checked daily and when the icon is clicked (`Update::Check`), a
# new version is applied by the owner from Configurações › Atualização e Novidades (`Update::Apply`), as a live job whose
# steps and outcome live in `<data>/update/job.json`, and Novidades tells in one sentence per version what changed
# (`Update::News`, from the CHANGELOG.md convention, `Update::Changelog`).
#
# Auto-sync and the daily check only look: no version is downloaded, unpacked or switched without the owner.
module Update
  SOURCE_FILE = "state.json"

  mattr_accessor :directory_source, default: -> { Health::Checks.machine.data_dir.join("update") }
  # The installed Brain's `versions/` folder holds this release (script/install); nil in a checkout or the preview.
  mattr_accessor :app_dir_source, default: -> {
    versions = Rails.root.realpath.dirname
    versions.dirname if versions.basename.to_s == "versions" && versions.dirname.join("current").symlink?
  }
  # The version this very Brain runs; a test stands in the version an update landed.
  mattr_accessor :version_source, default: -> { Brain::Constants::VERSION }

  class << self
    def directory = directory_source.call

    def app_dir = app_dir_source.call

    def installed_version = version_source.call

    # The Core judged sound by this very Brain: its instance folder and its databases, as `brain:update:health` reads them.
    def sound?
      [ Health::Checks.instance, Health::Checks.database ].none? { it.level == "erro" }
    end

    # The job of the update in progress or the last one, as the page and the evidence read it.
    def job = Brain::Updater::Job.new(directory)

    def state = State.new(directory.join(SOURCE_FILE))

    # The package's platform in the release's names (P8-01, P8-11). An update brings no Ruby: a release that pins another
    # one is the installer's (Brain::Updater::Package).
    def platform(kind = Brain::Platform.current.kind, cpu: RbConfig::CONFIG["host_cpu"])
      arm = cpu.start_with?("arm64", "aarch64")
      case kind
      when "apple_silicon" then "macos-arm64"
      when "intel_mac" then "macos-x86_64"
      when "linux", "wsl2" then arm ? "linux-arm64" : "linux-x86_64"
      end
    end

    def release_name(version, platform = self.platform) = "brain-#{version}-#{platform}"

    def newer?(version, than: installed_version)
      Gem::Version.new(version) > Gem::Version.new(than)
    rescue ArgumentError
      false
    end
  end
end
