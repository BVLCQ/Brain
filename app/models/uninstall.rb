# Desinstalar (spec/08 §9; the owner's pick D of `cfg-instancia`): what the owner chose to take off the machine, checked
# here, recorded as an event and written as a one-time ticket for Brain::Launcher::Uninstaller, which runs detached once
# the page has answered, since it stops the Brain that serves the page. The ticket is the only way in: no CLI verb or
# MCP tool starts an uninstall.
#
# The data folder stays unless the owner ticked "Apagar também meus dados" and typed the folder's name. It is the
# owner's alone, in person: an agent, even relaying him, never uninstalls Brain. Its event is irreversible (ADR-0003).
class Uninstall
  include ActiveModel::Model
  include ActiveModel::Attributes

  ITEMS = Brain::Launcher::Uninstaller::ITEMS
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
  validate :something_chosen, :service_goes_with_versions_and_data, :folder_named, :brain2_not_kept_there, unless: :blocked?

  class << self
    # Its event's declaration, as Eventable's act_of answers for a model, so Event#undo refuses it with the reason.
    def act_of(action)
      Eventable::Act.new(kind: "owner_act", undo: nil, irreversible: IRREVERSIBLE, decided: false) if action.to_s == "uninstall_started"
    end

    def available?
      availability.call
    end
  end

  def items=(value)
    super(ITEMS & Array(value).map(&:to_s))
  end

  # Nothing is removed while the login service's file cannot be read (Brain::Launcher::Uninstaller.blocked?).
  def blocked?
    Brain::Launcher::Uninstaller.blocked?(instance)
  end

  # What another data folder's Brain has, or may be using, and why each stays (Brain::Launcher::Uninstaller.staying).
  def staying
    @staying ||= Brain::Launcher::Uninstaller.staying(instance)
  end

  # What the page asks about. With the service staying, its box stops this Brain and leaves the service.
  def offered
    ITEMS - (staying.keys - %w[ service ])
  end

  def going
    items - staying.keys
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

    # The address his phones come by goes while Brain is still here to take it back: it stops with the service's box, whoever the service is.
    @address_left = items.include?("service") && !Phone::Way.turn_off

    Event.create! action: "uninstall_started", eventable_type: self.class.name, particulars: { items: going, delete_data:, kept: staying.keys.presence }.compact,
      prov: "declarado", source: "painel", occurred_on: Current.today, presence: Current.presence, actor_kind: Current.actor_kind,
      actor_name: Current.actor_name
    Brain::Launcher::Uninstaller.write_ticket(instance, items: items & offered, confirmation: (confirmation if delete_data))
    spawner.call(command, env: ENV.to_h.slice(*ENVIRONMENT))
    true
  end

  private
    def instance
      @instance ||= launcher.call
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
    end

    def something_chosen
      errors.add(:base, I18n.t("uninstalls.errors.nothing")) if (items & offered).empty? && !delete_data
    end

    def service_goes_with_versions_and_data
      errors.add(:base, I18n.t("uninstalls.errors.service_needed")) if ((items & offered).include?("versions") || delete_data) && items.exclude?("service")
    end

    # What was of a Brain 2 that he switched from, its routines and its entry in an agent, is kept in the data folder alone (Brain2::Aside) while it is not
    # back. It may never go back, with its agent gone for good, so a yes of its own lets it go with the data.
    def brain2_not_kept_there
      errors.add(:base, I18n.t("uninstalls.errors.brain2_kept")) if delete_data && !delete_brain2 && Brain2::Aside.current&.keeps?
    end

    def folder_named
      errors.add(:base, I18n.t("uninstalls.errors.folder_name", name: data_folder_name)) if delete_data && !Brain::Launcher::Uninstaller.confirms?(confirmation, instance.data_dir)
    end
end
