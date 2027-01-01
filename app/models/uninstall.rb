# Desinstalar (spec/08 §9; the owner's pick D of `cfg-instancia`): what the owner chose to take off the machine, checked
# here, recorded as an event and written as a one-time ticket for Brain::Launcher::Uninstaller, which runs detached once
# the page has answered, since it stops the Brain that serves the page. The ticket is the only way in: no CLI verb or
# MCP tool starts an uninstall.
#
# Two things need Brain itself to leave, so they go first, while the page waits (P8-20): what it registered in his agents (Agents), whose proof
# is in the database, and the memory server (MemoryServer), whose failure this page alone can say. A cut there leaves Brain in place, to
# be asked again. What stayed never stops the rest: `left` says it on the last page, and in a note beside the installer's logs, since the
# data folder that would say so may go.
#
# The data folder stays unless the owner ticked "Apagar também meus dados" and typed the folder's name. It is the
# owner's alone, in person: an agent, even relaying him, never uninstalls Brain. Its event is irreversible (ADR-0003).
class Uninstall
  include ActiveModel::Model
  include ActiveModel::Attributes

  # What the detached uninstaller removes, then what this class does before it.
  DETACHED = Brain::Launcher::Uninstaller::ITEMS
  ITEMS = [ *DETACHED, "memory", "agents" ].freeze
  NOTE = "o-que-ficou.txt"
  IRREVERSIBLE = "installing again brings back the service, icon, command and versions; deleted data come back only from a backup"

  # The environment the detached uninstaller needs: where Brain is, and how to reach the system's service manager.
  ENVIRONMENT = %w[ HOME PATH LANG BRAIN_DATA_DIR BRAIN_APP_DIR XDG_DATA_HOME XDG_CONFIG_HOME XDG_STATE_HOME XDG_RUNTIME_DIR
    DBUS_SESSION_BUS_ADDRESS WSL_DISTRO_NAME WSLENV ].freeze

  # Starts the uninstaller in its own process group, with nothing of the server's: not its input or output, nor any other
  # descriptor. After a restart in place the server's port is one a child would keep, and the Brain that an update or a
  # restore starts would have nowhere to listen. The updater and a restore's switch start through here too (Update::Apply), and
  # all three stop the owner's login service: the demo starts none.
  class_attribute :spawner, default: ->(argv, env:) {
    Demo.refuse_inside
    Process.detach(Process.spawn(env, *argv.map(&:to_s), unsetenv_others: true, close_others: true, pgroup: true, in: File::NULL, out: File::NULL, err: File::NULL))
  }

  # The installed Brain on this machine, as the launcher reads it.
  class_attribute :launcher, default: -> { Brain::Launcher::Instance.new }

  # Whether a systemd user manager answers here (Linux and WSL2 with systemd). The demo does not ask: it starts nothing there.
  class_attribute :systemd, default: -> { !Demo.inside? && system("systemctl", "--user", "show-environment", out: File::NULL, err: File::NULL, close_others: true) }

  # What asks launchd or systemd whose the service is, for the uninstaller's own refusals.
  class_attribute :runner, default: -> { Brain::Launcher::Runner.new }

  # The uninstall this process started. It goes with the process, as Brain does.
  class_attribute :started

  # A Brain script/install put on this machine; a checkout or the preview has nothing to uninstall.
  class_attribute :availability, default: -> {
    Health::Checks.machine.installed? && launcher.call.current_dir.join("lib/brain/launcher/uninstaller.rb").file?
  }

  attribute :items, default: -> { [] }
  attribute :delete_data, :boolean, default: false
  attribute :confirmation, :string
  # His yes to delete, with the data, what is kept of Brain 2 and nowhere else.
  attribute :delete_brain2, :boolean, default: false

  validate :service_readable, :nothing_switching
  validate :something_chosen, :service_goes_with_versions_and_data, :memory_goes_with_brain, :folder_named, :brain2_not_kept_there, unless: :blocked?
  validate :uninstaller_agrees, if: -> { errors.empty? }

  attr_reader :left, :note, :started_at

  class << self
    # Its event's declaration, as Eventable's act_of answers for a model, so Event#undo refuses it with the reason.
    def act_of(action)
      Eventable::Act.new(kind: "owner_act", undo: nil, irreversible: IRREVERSIBLE, decided: false) if action.to_s == "uninstall_started"
    end

    def available?
      availability.call
    end

    # The uninstall at work, whose last page a reload shows again: nothing is asked while its uninstaller may still start. One that Brain
    # outlived did not end, or was not to stop it, and he may ask again.
    def under_way = started&.then { it if it.started_at > Brain::Launcher::Uninstaller::TICKET_TTL.seconds.ago }
  end

  def items=(value)
    super(ITEMS & Array(value).map(&:to_s))
  end

  # Nothing is removed while the login service's file cannot be read (Brain::Launcher::Uninstaller.blocked?).
  def blocked?
    Brain::Launcher::Uninstaller.blocked?(instance)
  end

  # What another data folder's Brain has, or may be using, and why each stays (Brain::Launcher::Uninstaller.staying, MemoryServer#standing).
  def staying
    @staying ||= detached_staying.merge({ "memory" => memory }.select { |_, standing| standing.in?(%i[ other unsure ]) })
  end

  # What the page asks about, as it was before anything went. With the service staying, its box stops this Brain and leaves the service.
  def offered
    @offered ||= ITEMS - (staying.keys - %w[ service ]) - [ ("memory" if memory == :none), ("agents" if agents.names.empty?) ]
  end

  def going
    (items & offered) - staying.keys
  end

  # How the memory server stands (MemoryServer#standing). Nothing is asked of Docker where there is no Brain to uninstall.
  def memory = @memory ||= self.class.available? ? memory_server.standing : :none

  def memory_volumes = memory_server.volume_words
  def memory_keeps_volumes? = memory_server.keeps_volumes?
  def memory_container? = memory_server.container?
  def memory_others = memory_server.other_words

  # Whether Brain itself stops: with only the icon ticked, say, it goes on.
  def stops? = items.include?("service")

  # What he was asked about and left unticked.
  def unticked = offered - staying.keys - items

  # What the last page says that leaves: not the memory server where it stayed, or where only its volumes were and he keeps them, nor the
  # agents where each of them did.
  def gone
    going - [ ("memory" if server_left? || !(memory_container? || delete_data)),
      ("agents" if (agent_names - left.reject { it.key == :skill_changed }.map { it.values[:agent] }).empty?) ]
  end

  # Its texts stay in Docker, with no container, because he keeps his data.
  def memory_kept? = going.include?("memory") && !delete_data && !server_left?

  # What went out of his agents' files although it was not as Brain writes it.
  def changed = agents.changed

  # Where the terminal's authorization is, when it is this Brain's: it goes with the command, and stays with it.
  def terminal = (agents.terminal_path if agents.terminal?)
  def agent_names = agents.names
  def agents_by_hand? = agents.by_hand?

  # What stays whatever is ticked, by the page's words: other programs may use it, or it is not Brain's to take.
  def always_staying
    [ :tools, (:memory_tools unless memory == :none), :window, (:logs if instance.logs_dir.directory?), backups_outside, (:other_server if other_server) ].compact
  end

  # Where his texts are in a memory server that is not Brain's (P5-14), which no uninstall reaches: its host and Brain's bank there, or nil.
  def other_server
    setup = MemorySetup.current
    { host: setup.server_host, bank: setup.server_bank } if setup.elsewhere?
  end

  def logs_folder = instance.logs_dir.to_s
  def backups_folder = Backup::Folder.current.to_s

  # Whether there are copies of the backup that go with the data: in the default folder, whatever folder he has now, or in his, inside the data.
  def backups_inside?
    return @backups_inside if defined?(@backups_inside)

    @backups_inside = [ Backup::Folder.default, Backup::Folder.current ].any? { in_data?(it) && Backup::Shelf.new(it).copies.any? }
  end

  def versions_folder
    instance.app_dir.to_s
  end

  def data_folder_name
    instance.data_dir.basename.to_s
  end

  # The extensions whose address, the way his phones came by, could not be taken back before Brain goes.
  def addresses_left = @address_left ? Phone::Way.leaving.map { Extension::Natives.title_of(it) } : []

  # Records the owner's choice and starts the uninstaller; false when the choice does not hold.
  def save
    refuse_unless_owner
    return false unless valid?
    raise Brain::Error::Validation.new(I18n.t("uninstalls.unavailable"), field: "base") unless self.class.available?

    going = self.going
    backups_inside?
    @left = []

    # The address his phones come by goes while Brain is still here to take it back: it stops with the service's box, whoever the service is.
    @address_left = items.include?("service") && !Phone::Way.turn_off
    @left += agents.call if going.include?("agents")
    @left += agents.forget_terminal if going.include?("command")

    Event.create! action: "uninstall_started", eventable_type: self.class.name, particulars: { items: going, delete_data:, kept: staying.keys.presence }.compact,
      prov: "declarado", source: "painel", occurred_on: Current.today, presence: Current.presence, actor_kind: Current.actor_kind,
      actor_name: Current.actor_name
    @left += memory_server.stop_decider if items.include?("service")
    @left += memory_server.call(data: delete_data) { forget_the_server_here } if going.include?("memory")
    # With the data folder gone, only the note says that a server he was not asked about may have his texts.
    @left << memory_server.unasked if delete_data && staying.key?("memory")
    write_note
    Brain::Launcher::Uninstaller.write_ticket(instance, items: items & offered & DETACHED, confirmation: (confirmation if delete_data))
    spawner.call(command, env: ENV.to_h.slice(*ENVIRONMENT))
    @started_at = Time.current
    self.class.started = self
    true
  end

  private
    def instance
      @instance ||= launcher.call
    end

    def detached_staying = @detached_staying ||= Brain::Launcher::Uninstaller.staying(instance)

    # Whether another Brain may be on this computer: what keeps the versions.
    def shared? = detached_staying.key?("versions")

    def agents = @agents ||= Agents.new(shared: shared?)
    def memory_server = @memory_server ||= MemoryServer.new(shared: shared?)

    def server_left? = left.any? { it.key.in?(%i[ server server_busy container ]) }

    # Copies in a folder of his stay. One that does not answer now, a disk that is not plugged in, may have some.
    def backups_outside
      folder = Backup::Folder.current
      if in_data?(folder) then nil
      elsif !folder.path.directory? then :backups_unread
      elsif Backup::Shelf.new(folder).copies.any? then :backups
      end
    end

    def in_data?(folder)
      folder.default? || "#{folder}/".start_with?("#{instance.data_dir.exist? ? instance.data_dir.realpath : instance.data_dir}/")
    end

    # What Brain says that this computer's server has is over: the account in use, or the one set aside while the memory is in another.
    def forget_the_server_here
      return Memory::Document.take_over([]) unless MemorySetup.current.elsewhere?

      Memory::Runtime.new.state.update(aside: nil)
    end

    # What stayed, and what went that he may have changed, kept where the uninstall does not reach, for him alone. Without it the last page still
    # says so. With nothing to say, the note of an uninstall before goes.
    def write_note
      path = instance.logs_dir.join(NOTE)
      lines = note_lines
      return (path.delete if path.file? || path.symlink?) if lines.empty?

      path.dirname.mkpath
      draft = path.sub_ext(".#{SecureRandom.hex(4)}.partial")
      File.open(draft, File::WRONLY | File::CREAT | File::EXCL, 0o600) { it.write(lines.join("\n"), "\n") }
      File.rename(draft, path)
      @note = path.to_s
    rescue SystemCallError => error
      Rails.error.report(error, handled: true)
    ensure
      FileUtils.rm_f(draft) if draft
    end

    def note_lines
      stayed = left.map(&:to_s)
      stayed << I18n.t("configurations.uninstalls.create.address_left", titles: addresses_left.to_sentence) if addresses_left.any?
      stayed << I18n.t("uninstalls.other_server", **other_server) if delete_data && other_server
      at = I18n.l(Current.today, format: "%d/%m/%Y")
      [ (I18n.t("uninstalls.note", at:) if stayed.any?), *stayed.map { "- #{it}" }, (I18n.t("uninstalls.note_changed", at:) if changed.any?), *changed.map { "- #{it}" } ].compact
    end

    def refuse_unless_owner
      case Current.voice
      when "owner" then nil
      when "unattended", nil then raise Brain::Error::ForbiddenPresence, I18n.t("uninstalls.refusals.unattended")
      else raise Brain::Error::GateRequired, I18n.t("uninstalls.refusals.agent")
      end
    end

    # Under systemd the uninstaller runs as a unit of its own, so stopping Brain's unit does not stop it too.
    def command
      brain = [ RbConfig.ruby, instance.current_dir.join("lib/brain/launcher/uninstaller.rb") ]
      return brain if instance.macos? || !systemd.call

      [ "systemd-run", "--user", "--collect", "--quiet", *ENV.to_h.slice(*ENVIRONMENT).map { "--setenv=#{it.join("=")}" }, *brain ]
    end

    def service_readable
      errors.add(:base, I18n.t("uninstalls.errors.service_unreadable")) if blocked?
    end

    # A restore, or an import into this Brain, stops and starts it and moves its data folder's insides, by a program of its own. The switch from
    # Brain 2, or the way back, cut by this would leave him with half of each.
    def nothing_switching
      errors.add(:base, I18n.t("uninstalls.errors.restoring")) if Backup::Restore.under_way?
      errors.add(:base, I18n.t("uninstalls.errors.switching")) if Brain2::Switch.at_work?
      errors.add(:base, I18n.t("uninstalls.errors.memory_busy")) if items.include?("memory") && offered.include?("memory") && memory_server.busy?
    end

    def something_chosen
      if (items & offered & DETACHED).empty? && !delete_data && going.exclude?("memory")
        errors.add(:base, I18n.t(going.any? ? "uninstalls.errors.only_agents" : "uninstalls.errors.nothing"))
      end
    end

    def service_goes_with_versions_and_data
      errors.add(:base, I18n.t("uninstalls.errors.service_needed")) if ((items & offered).include?("versions") || delete_data) && items.exclude?("service")
    end

    # A Brain that goes on would put its server back; and what the server read is his data, which nothing would name once the folder goes.
    def memory_goes_with_brain
      if going.include?("memory") then errors.add(:base, I18n.t("uninstalls.errors.memory_needs_service")) if items.exclude?("service")
      elsif delete_data && offered.include?("memory") then errors.add(:base, I18n.t("uninstalls.errors.memory_with_data"))
      end
    end

    # What was of a Brain 2 that he switched from, its routines and its entry in an agent, is kept in the data folder alone (Brain2::Aside) while it is not
    # back. It may never go back, with its agent gone for good, so a yes of its own lets it go with the data.
    def brain2_not_kept_there
      errors.add(:base, I18n.t("uninstalls.errors.brain2_kept")) if delete_data && !delete_brain2 && Brain2::Aside.current&.keeps?
    end

    def folder_named
      if delete_data && !Brain::Launcher::Uninstaller.confirms?(confirmation, instance.data_dir)
        errors.add(:base, I18n.t("uninstalls.errors.folder_name", name: data_folder_name))
      end
    end

    # The uninstaller judges it all again once the page answered. What it would refuse is asked of it here, before the agents and the memory go for a
    # removal that would not run.
    def uninstaller_agrees
      why = Brain::Launcher::Uninstaller.new(instance, runner: runner.call).refusal(items & offered & DETACHED, delete_data, (confirmation if delete_data))
      why ||= :folder_closed unless Brain::Launcher::Uninstaller.takes_tickets?(instance)
      errors.add(:base, I18n.t(why == :folder_his ? :folder_not_brains : why, scope: "uninstalls.errors", name: data_folder_name)) if why
    end
end
