# "Atualizar agora" (B-08, spec/08 §5): the owner's act, in person: there is no CLI verb or MCP tool for it, and an agent,
# even relaying him, can only point to the button. It records the
# owner's choice, starts the live job (`Update::ApplyJob`: download, verify, unpack) and hands the switch to the detached
# updater (`bin/brain-updater`: stop, back up, migrate, switch, start, health, and the switch-back on a failure), which
# has to outlive the Brain it stops. An unattended run only checks; it never applies.
#
# Nothing of the installed version changes until the package passed its checksum (and its signature, when a key is
# configured) and its folder holds the Brain it says it is with the Ruby this one runs. Its event is irreversible
# (ADR-0003): the version it replaces stays in the app folder and the databases it migrated are kept in a backup, but
# going back is a restore the owner decides, since it would lose what he wrote since.
class Update::Apply
  include ActiveModel::Model

  MAX_PACKAGE = 1.gigabyte
  IRREVERSIBLE = "the version it replaced stays installed and the databases are kept in a backup, but going back means losing what was written after the update, so it is the owner's restore, not an undo"
  # The environment the detached updater needs: where Brain is, and how to reach the system's service manager.
  ENVIRONMENT = Uninstall::ENVIRONMENT

  class_attribute :spawner, default: Uninstall.spawner
  class_attribute :systemd, default: Uninstall.systemd
  # A Brain script/install put on this machine, laid out as `versions/` and `current`; a checkout has nothing to switch.
  class_attribute :availability, default: -> { Health::Checks.machine.installed? && Update.app_dir.present? }

  # Its events' declarations, as Eventable's act_of answers for a model, so Event#undo refuses the first with its reason.
  def self.act_of(action)
    case action.to_s
    when "update_started" then Eventable::Act.new(kind: "owner_act", undo: nil, irreversible: IRREVERSIBLE, decided: false)
    when "update_applied", "update_rolled_back", "update_failed" then Eventable::Act.new(kind: "fact", undo: nil, irreversible: nil, decided: false)
    end
  end

  def self.available? = availability.call

  # Starts the detached program that switches folders with Brain stopped, for an update or, with `restore`, for a restore.
  def self.launch(*arguments) = spawner.call(program(*arguments), env: environment)

  def self.environment
    ENV.to_h.slice(*ENVIRONMENT).merge("BRAIN_DATA_DIR" => Health::Checks.machine.data_dir.to_s, "BRAIN_APP_DIR" => Update.app_dir.to_s)
  end

  # Under systemd the program runs as a unit of its own, so stopping Brain's unit does not stop it too.
  def self.program(*arguments)
    brain = [ RbConfig.ruby, Rails.root.join("bin/brain-updater").to_s, *arguments ]
    return brain unless Brain::Platform.current.kind.in?(%w[ linux wsl2 ]) && systemd.call

    [ "systemd-run", "--user", "--collect", "--quiet", *environment.map { "--setenv=#{it.join("=")}" }, *brain ]
  end
  private_class_method :environment, :program

  # Starts the update to the version the last check found; raises when it cannot be started, with the reason in words.
  def save
    refuse_unless_owner
    found = Update.state.available or raise Brain::Error::Validation.new(I18n.t("update.errors.nothing_new"), field: "base")
    raise Brain::Error::Validation.new(I18n.t("update.errors.unavailable"), field: "base") unless self.class.available?
    raise Brain::Error::Validation.new(I18n.t("update.errors.running"), field: "base") if Update.job.running?
    raise Brain::Error::Validation.new(I18n.t("update.errors.restoring"), field: "base") if Backup::Restore.under_way?
    raise Brain::Error::Validation.new(I18n.t("update.errors.importing"), field: "base") if Brain2::Import.at_work?
    raise Brain::Error::Validation.new(I18n.t("update.errors.switching"), field: "base") if Brain2::Switch.at_work?

    plan = { "version" => found["version"], "name" => Update.release_name(found["version"]), "from" => Update.installed_version,
      "package" => found["package"], "package_url" => found["package_url"], "sums_url" => found["sums_url"],
      "signature_url" => found["signature_url"], "passages_url" => found["passages_url"] }
    Update.job.start(plan)
    begin
      Event.create! action: "update_started", eventable_type: self.class.name, particulars: { from: plan["from"], to: plan["version"] },
        prov: "declarado", source: "painel", occurred_on: Current.today, presence: Current.presence, actor_kind: Current.actor_kind,
        actor_name: Current.actor_name
      Update::ApplyJob.perform_later
    rescue StandardError
      Update.job.finish(:failed, reason: :unexpected)
      raise
    end
    true
  rescue Brain::Updater::Job::Busy
    raise Brain::Error::Validation.new(I18n.t("update.errors.running"), field: "base")
  end

  # The live job's first three steps, run by Update::ApplyJob; the rest is the updater's.
  def perform
    job = Update.job
    plan = job.read.fetch("plan")
    package, vouched_by = fetch_package(job, plan)
    release = unpack(job, plan, package, vouched_by)
    # Native local extensions (spec/11 §8): their state saved, each pre-checked on the new release, and the next start
    # left to the Core alone. Nothing of it stops the update.
    Extension::Natives.prepare_update(job, release)
    self.class.launch
  rescue Brain::Updater::Package::Refused => error
    refuse(job, error.reason, error.message)
  rescue Outbound::Refused, Outbound::TooManyRedirects, Outbound::TooLarge, SocketError, SystemCallError, IOError, Timeout::Error, OpenSSL::SSL::SSLError, Net::ProtocolError => error
    refuse(job, :download, "#{error.class}: #{error.message}")
  rescue StandardError => error
    Rails.logger.warn(error.backtrace.first(6).join("\n"))
    refuse(job, :unexpected, "#{error.class}: #{error.message}")
  ensure
    FileUtils.rm_rf(download_dir) if download_dir
  end

  private
    def refuse_unless_owner
      case Current.voice
      when "owner" then nil
      when "unattended", nil then raise Brain::Error::ForbiddenPresence, I18n.t("update.refusals.unattended")
      else raise Brain::Error::GateRequired, I18n.t("update.refusals.agent")
      end
    end

    # The package and its list of checksums, downloaded (download), then checked (verify). Nothing is trusted from the
    # check's state: the list is fetched again, with the package. Answers the package, and what its version must go on trusting.
    def fetch_package(job, plan)
      job.step(:download, :running)
      @download_dir = Update.directory.join("downloads", SecureRandom.hex(4)).tap { it.mkpath(mode: 0o700) }
      sums = download(plan["sums_url"], "SHA256SUMS", limit: 1.megabyte).binread.force_encoding(Encoding::UTF_8)
      signature = (download(plan["signature_url"], "SHA256SUMS.sig", limit: 1.kilobyte).binread if plan["signature_url"])
      papers = plan["passages_url"] ? download(plan["passages_url"], Brain::Updater::Passages::NAME, limit: Brain::Updater::Passages::MAX_BYTES).binread : ""
      tarball = download(plan["package_url"], plan["package"], limit: MAX_PACKAGE)
      job.step(:download, :done)

      job.step(:verify, :running)
      key = verify(plan, sums, signature, papers, tarball)
      job.step(:verify, :done)
      [ tarball, ({ key:, papers: } if Update::Source.shipped_key_vouches?) ]
    end

    def download(url, name, limit:)
      raise Brain::Updater::Package::Refused.new(:download, "the release has no #{name}") if url.blank?

      path = @download_dir.join(name)
      File.open(path, "wbx", 0o600) do |file|
        response = Outbound.get("update.download", url, payload_class: "none", headers: { "User-Agent" => "Brain/#{Brain::Constants::VERSION}" }, into: file, limit:)
        raise Brain::Updater::Package::Refused.new(:download, "#{name}: #{response.code}") unless response.is_a?(Net::HTTPSuccess)
      end

      path
    end

    # The papers only say which key to ask for: the release's own signature by it is what lets the release in.
    def verify(plan, sums, signature, papers, tarball)
      key = Update::Source.key_for(papers)
      Brain::Updater::Package.signature!(sums, signature, key) if key
      Brain::Updater::Package.checksum!(tarball, plan["package"], Brain::Updater::Package.sums(sums))
      key
    end

    def unpack(job, plan, tarball, vouched_by)
      job.step(:unpack, :running)
      versions = Update.app_dir.join("versions")
      sha256 = Brain::Updater::Package.sha256(tarball)
      release = versions.join(plan["name"])
      unless release.join(".brain-sha256").file? && release.join(".brain-sha256").read.strip == sha256 && release.join("bin/rails").file? && Brain::Updater::Package.keeps_trust?(release, vouched_by)
        release = Brain::Updater::Package.unpack(tarball, versions:, name: plan["name"], version: plan["version"], sha256:, vouched_by:)
      end
      job.step(:unpack, :done)
      release
    end

    # What a step that refused leaves: that step failed, the job failed with nothing changed, and the log keeps the detail.
    def refuse(job, reason, detail)
      Rails.logger.warn("update refused (#{reason}): #{detail}")
      current = job.read&.fetch("steps")&.find { |_, step| step["state"] == "running" }&.first
      job.step(current, :failed) if current
      job.finish(:failed, reason:)
    end

    attr_reader :download_dir
end
