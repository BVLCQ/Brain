# Conectar, Testar agora and Desconectar, and the agent's config folder (F-09, U4, spec/07 §6, ADR-0016): what Brain
# installs in an agent's home for it to reach Brain, and takes away again.
#
# - Conectar is a live job (Harness::Kinds): the token, Brain's server in the agent's config, the CLI, the skill, and a
#   test through the registration. Its `connected` event, recorded once all of that is in place, undoes by Desconectar.
# - Desconectar removes what is on disk first, whatever the flags say, so a Conectar that stopped halfway is cleaned up
#   too, and only then revokes the token and records `disconnected`, which is irreversible: the token stays revoked. It takes
#   away only what is this Brain's (`taken_by_another?`), as Desinstalar does, and answers what stayed and what he had changed.
# - The config folder is judged (Harness::ConfigFolder) before anything uses it. Changing it on a connected agent moves
#   the connection: Brain's files leave the old folder, and Conectar runs again in the new one.
#
# Each of these is the owner's, in his own session: Conectar issues a token, and the rest writes in his home on his
# word alone (ADR-0016 item 12).
module Harness::Connectable
  extend ActiveSupport::Concern

  # The live jobs a harness runs (Harness::Kinds).
  RUN_KINDS = %w[ harness_connect harness_test ].freeze

  # Brain's server in an agent's config is told by the token file it reads (Registration::Server#ours?), whatever address
  # it was registered with, so a removal may name any loopback one.
  REMOVAL_URL = "http://127.0.0.1:#{Brain::Constants::INSTALLED_PORT}".freeze

  # Why Testar agora stops before it calls anything, by what it read of the registration.
  PROBE_REFUSALS = { missing: :probe_missing, changed: :probe_changed, foreign: :probe_foreign }.freeze

  # What Conectar installs in the home, in the order Desconectar takes it away: the server, the recall hook (where the
  # agent has one, Harness::Hook), the token file and the skill.
  INSTALLED_PARTS = %i[ server hook token_file skill ].freeze

  # What a Desconectar's event says stayed in the home, when something did (its line's variants, under
  # activities.variants harness_disconnected kept), by the parts that stayed (`kept.sort`, symbols in order). The
  # token file is said only when it stayed alone: beside any other part, the line already says the token was revoked,
  # which it is whatever happens to its file. So each word names the parts of the server, the skill and the hook that
  # stayed, and the token file's presence beside them changes nothing. The rules' file comes before them all (`rules`): what
  # he allowed is still there; then `aside`, a rule that a restore set aside and nothing runs with. Three more say why, not
  # what (`kept_word`): `another`, the files are another Brain's; `yours`, what he had made his own there; `unread`, nobody could read
  # whose they are.
  KEPT_WORDS = {
    [ :token_file ] => "token_file",
    [ :server ] => "server", [ :skill ] => "skill", [ :hook ] => "hook",
    %i[ server skill ] => "both", %i[ server hook ] => "server_hook", %i[ hook skill ] => "skill_hook", %i[ hook server skill ] => "all",
    [ :server, :token_file ] => "server", %i[ skill token_file ] => "skill", %i[ hook token_file ] => "hook",
    [ :server, :skill, :token_file ] => "both", [ :hook, :server, :token_file ] => "server_hook", [ :hook, :skill, :token_file ] => "skill_hook",
    [ :hook, :server, :skill, :token_file ] => "all"
  }.freeze

  # What a removal did in the agent's home, for Desconectar and Desinstalar to tell: each part that would not go, with its
  # refusal; of what he had changed by hand, the files of the parts that went all the same, the folders of the skills that stayed
  # and the file whose server of Brain's name is now his own. `another`: the files are another Brain's, and nothing in them was touched.
  # `unread`: what says whose they are could not be read, and nothing but what he allowed was.
  Removal = Data.define(:refusals, :changed, :skills, :own_server, :another, :unread) do
    def initialize(refusals: {}, changed: {}, skills: [], own_server: nil, another: false, unread: false) = super

    # Something of his stayed because it is his.
    def his? = skills.any? || own_server.present?

    # What a second try answers, with what the first had already found.
    def after(earlier) = with(changed: earlier.changed.merge(changed), own_server: own_server || earlier.own_server)
  end

  included do
    acts :connected, as: :owner_act, undo: ->(_event, **) { in_words { disconnect } }
    acts :disconnected, as: :owner_act, irreversible: "the agent's token is revoked for good: connecting again issues a new one"
    acts :scopes_changed, as: :owner_act, undo: ->(event, **) { in_words { change_scopes(event.particulars["before"]) } }
    acts :config_folder_changed, as: :owner_act, irreversible: "the owner types the other folder again, and a connected agent is connected again there"

    scope :connected, -> { where(mcp_registered: true).or(where(cli_installed: true)).or(where(skill_installed: true)).or(where(hook_installed: true)) }
  end

  class_methods do
    # The harness of one of Harness::Agent's agents: the one saved, or a new one, not saved until Conectar or the config
    # folder needs it. Its slug is the agent's kind; a second account of the same agent needs a slug of its own.
    def of(kind)
      agent = Harness::Agent.fetch(kind)
      find_by(slug: agent.kind) || new(slug: agent.kind, name: agent.name, agent_kind: agent.kind)
    end

    # The scopes a new connection's token gets (F-03): reading always, relaying and writing as the owner ticks them.
    def scopes(relay:, write:)
      [ "read", ("relay" if relay), ("write" if write) ].compact
    end
  end

  def agent
    Harness::Agent.fetch(agent_kind)
  end

  # Something of Brain's is installed for it.
  def connected?
    mcp_registered || cli_installed || skill_installed || hook_installed
  end

  # Conectar: starts its live job (Harness::Kinds), which a page follows step by step. `url` is this Brain's address, the
  # one the registration names. It starts with no allow rule: one left by a Desconectar from before #138 goes here.
  # `skills` is the extensions' skills the page named (Extension::Skills): when they are not the ones of now, nothing
  # starts, and he looks again. Nor does anything when the agent left this computer since the page was drawn.
  def connect(scopes:, url:, skills: [])
    AccessToken.refuse_unless_voice "owner"
    server(url:)
    refuse_while_running
    refuse_when_gone
    if skills.sort != Extension::Skills.offered.map(&:token).sort
      raise Brain::Error::Validation.new(I18n.t("harnesses.refusals.skills_changed", agent: name), field: "skills")
    end

    transaction do
      save! if new_record?
      withdraw_every_rule unless connected? && !leftover?
      Run.start(:harness_connect, arguments: { harness: id, scopes:, url:, skills: })
    end
  end

  # The extensions' skills he said yes to for this agent: those of the newest Conectar that wrote its skill.
  def consented_skills
    return [] unless persisted?

    writer = runs.where(kind: "harness_connect").includes(:steps).find { |run| run.steps.any? { it.key == "skill" && it.done? } }
    writer&.arguments&.dig("skills").to_a
  end

  # Of the extensions' skills there are now (Extension::Skills), those this agent does not have in its folder. For one that
  # ships with Brain the folder says so, whatever he said yes to: an install may have written it since, or taken it away.
  # For another's, his yes at Conectar does, which alone writes it.
  def missing_skills
    consented = consented_skills
    missing = Extension::Skills.offered.reject { !it.brain? && consented.include?(it.token) }
    folder = skill if missing.any?(&:brain?)
    missing.reject { it.brain? && folder.holds?(it.files) }
  rescue Brain::Cli::Failure, Harness::Refused
    missing
  end

  # Testar agora, on its own: the registration read back, and a call through it.
  def start_test(url:)
    AccessToken.refuse_unless_voice "owner"
    raise Brain::Error::Validation.new(I18n.t("harnesses.refusals.not_connected", agent: name), field: "agent") unless persisted? && connected?
    server(url:)
    refuse_while_running

    Run.start(:harness_test, arguments: { harness: id, url: })
  end

  # Desconectar: the allow rules (Harness::Permissible), Brain's server, the token file and the skill leave the home first
  # (pitfall 43), then the token is revoked
  # and its unfinished jobs stop, in one change with the event. A part the home will not give up (an agent's config the
  # owner left unparseable, a link in the way) stays, and its flag with it, so Desconectar can be pressed again once he
  # fixes it; the token is revoked all the same, as that is Desconectar's promise. Files that are another Brain's by now stay whole, and
  # the token this one had for the agent is revoked too. Answers the Removal.
  def disconnect
    AccessToken.refuse_unless_voice "owner"
    refuse_while_running
    removal = leave_files
    kept = removal.refusals.keys

    transaction do
      runs.reject(&:finished?).each(&:cancel)
      access_tokens.active.each(&:revoke)
      update!(mcp_registered: kept.include?(:server), cli_installed: false, skill_installed: kept.include?(:skill), hook_installed: kept.include?(:hook))
      track_event :disconnected, particulars: { agent: name, kept: kept_word(removal) }.compact
    end
    removal
  end

  # The connected agent's scopes (F-03), changed by a new token with them in its file and the old one revoked, as
  # Conectar's first step does: a token's scopes never widen in place (P4-01). Answers whether they changed.
  def change_scopes(scopes)
    AccessToken.refuse_unless_voice "owner"
    raise Brain::Error::Validation.new(I18n.t("harnesses.refusals.not_connected", agent: name), field: "agent") unless persisted? && connected?
    refuse_while_running
    refuse_when_taken
    before = access_tokens.active.order(:id).last&.scopes
    raise Brain::Error::Validation.new(I18n.t("harnesses.refusals.no_token", agent: name), field: "scopes") unless before

    if before.sort == scopes.sort
      false
    else
      install_token(scopes) { track_event :scopes_changed, particulars: { agent: name, before:, after: scopes } }
      true
    end
  end

  # The folder the owner typed, judged; empty is the agent's default account. Whatever Brain may have left in the folder
  # it used (a connection, or a Conectar that stopped partway) leaves it first, all of it or the folder stays (pitfall
  # 43), and the agent's unfinished jobs stop, so Tentar de novo never carries on in the new folder with the old one's
  # state. A connected agent then runs Conectar again in the new one, with the scopes it had; any other has its token
  # revoked, which the event's `cleaned` says (its line's variant, under activities.variants
  # harness_config_folder_changed cleaned). Answers whether it changed.
  def change_config_folder(text, url:)
    AccessToken.refuse_unless_voice "owner"
    folder = Harness::ConfigFolder.judge(text, home:, data_dir: Harness.machine.data_dir)
    raise Harness::Refused.new(:config_folder_unsupported) if folder.present? && !agent.config_folder?

    if folder == config_dir
      false
    else
      reconnect = connected? && !leftover?
      server(url:) if reconnect
      refuse_while_running
      refuse_when_gone(folder) if reconnect
      scopes = access_tokens.active.order(:id).last&.scopes || AccessToken::DRAFT_SCOPES
      skills = consented_skills
      if (cleaned = traces?)
        refuse_when_taken
        remove_installed(strict: true)
      end

      transaction do
        runs.reject(&:finished?).each(&:cancel) if persisted?
        access_tokens.active.each(&:revoke) unless reconnect
        update!(config_dir: folder, mcp_registered: false, cli_installed: false, skill_installed: false, hook_installed: false)
        track_event :config_folder_changed, particulars: { agent: name, folder: folder.present?, reconnect:, cleaned: (true if cleaned && !reconnect) }.compact
        Run.start(:harness_connect, arguments: { harness: id, scopes:, url:, skills: }) if reconnect
      end
      true
    end
  end

  # A Desconectar left some of Brain's files the home would not give up: something is still installed, but not the
  # connection Conectar records, whose CLI flag only Conectar sets and Desconectar always clears. Agentes offers
  # Desconectar again, never Testar agora or the scopes, as the token is revoked.
  def leftover?
    connected? && !cli_installed
  end

  # What keeps another of its jobs from going to work now, in words, or nil: two would write in the same home, and the switch from Brain 2
  # goes through every agent's (P9-03b).
  def busy(but: nil)
    if Brain2::Switch.at_work? then I18n.t("harnesses.refusals.switching")
    elsif persisted? && runs.at_work(RUN_KINDS, but:) then I18n.t("harnesses.refusals.running", agent: name)
    end
  end

  # Its live jobs, the newest first.
  def runs
    Run.where(kind: RUN_KINDS).where("json_extract(arguments, '$.harness') = ?", id).order(id: :desc)
  end

  # Asked before Conectar starts and again right before each step that writes (Harness::Kinds.write): an agent uninstalled
  # meanwhile never gets its folder made again, nor is said to be connected (#384). What Agentes says of it decides, its
  # detection: a program that never made its folder still gets it. A config folder of its own must be there too: Brain
  # never makes one.
  def refuse_when_gone(folder = config_dir)
    raise Harness::Refused.new(:agent_gone) unless agent.detected?(home:, path: Harness.machine.path)
    raise Harness::Refused.new(:config_folder_missing, path: folder) if folder.present? && !File.directory?(folder)
  end

  # Asked before anything but a new token is written or read for the agent: with another Brain's in its file, a change here would break
  # that one's connection. Conectar's first step is what takes the agent for this Brain.
  def refuse_when_taken
    raise Harness::Refused.new(:of_another) if taken_by_another?
  end

  # Desinstalar (Uninstall::Agents, P8-20): whether Brain may have left something in this agent's home, a skill that
  # `brain skill install` wrote with no connection included.
  def anything_installed? = to_disconnect? || skill_folders.any?

  # Whether the token in this agent's file is another Brain's, or this one cannot prove that it is not: the one judgment of Desconectar
  # and Desinstalar. The file, and so the entries that name it, have one path for every Brain of this computer: the last to connect the
  # agent has them. Knowing the token proves nothing by itself, since a restored or copied Brain knows the original's.
  #
  # - The mark beside the token names the data folder that put it there. This one's is its own, whatever its database says. Another that is
  #   there is another's; one that is gone was moved or deleted, and then who knows the token has it.
  # - With no mark (a Conectar from before marks), it is its own when it knows the token and the entry names its port.
  def taken_by_another?
    token = token_file.token
    return false if token.blank?

    if (folder = token_file.signed_by)
      !own_data_folder?(folder) && (there?(folder) || !issued?(token))
    else
      !issued?(token) || registered_elsewhere?
    end
  end

  # The folders where a skill of Brain's still is, changed by hand or not.
  def skill_folders
    Brain::ServerName::NAMES.select { skill(name: it).installed? }.map { File.join(agent.skills_root(home:, config_dir:), it) }
  rescue Brain::Cli::Failure
    []
  end

  # Desconectar, or only the skill of an agent that is not connected. An open agent writes its own config, so it is tried again.
  # Answers the Removal, as Desconectar does.
  def leave_home(tries: 3)
    return telling_what_was_his { { skill: refusal_of { remove_part(:skill) } }.compact } unless to_disconnect?

    removal = disconnect
    removal = disconnect.after(removal) while removal.refusals.values.any? { it.reason == :changed_meanwhile } && (tries -= 1).positive?
    removal
  end

  # Conectar's steps (Harness::Kinds). Each, run again, finds its own work done or does it again harmlessly.

  # A new token, in its file, before the old ones are revoked: an agent in the middle of a call keeps working until it
  # reads the new one. A file that cannot be written revokes the token it was for, which then exists nowhere. The token
  # is saved before its file is written, so a rollback never leaves the file holding a token that does not exist; the old
  # ones are revoked in one change with what the block records.
  def install_token(scopes)
    previous = access_tokens.active.to_a
    issued = AccessToken.issue(scopes:, harness: self)

    begin
      token_file.sign(issued.token, data_dir: Harness.machine.data_dir)
      token_file.write(issued.token)
    rescue Harness::Refused
      issued.revoke
      raise
    end

    transaction do
      previous.each(&:revoke)
      yield if block_given?
    end
  end

  def register_server(url:)
    registration.register(server(url:))
  end

  # The registration calls the wrapper by its absolute path, so an agent needs no PATH (ADR-0016 item 8); without the
  # wrapper the registration would call nothing.
  def check_cli
    raise Harness::Refused.new(:cli_missing) unless Harness.machine.executable?(Harness.machine.command)
  end

  def install_skill(skills: [])
    skill(skills, official: Extension::Skills.official(skills)).call
    skills_of_other_names.each(&:uninstall)
  rescue Brain::Cli::Failure
    raise Harness::Refused.new(:skill)
  end

  # Conectar's hook step (spec/07 §6 step 4, H-05): the recall hook where the agent has one (Harness::Hook), nothing
  # for an agent that has none.
  def install_hook(url:)
    hook(url:)&.install
  end

  # Whether the agent's hook is part of what Conectar installs here (the agent has a prompt-submit hook Brain knows).
  def installs_hook? = agent.hook?

  # The recall hook of this harness, or nil for an agent without one. `url` is this Brain's address as Conectar was
  # given it; Desconectar needs none (the entry is judged by the token file it names).
  def hook(url: REMOVAL_URL)
    Harness::Hook.new(self, home:, url:) if agent.hook? && persisted?
  end

  # What Conectar installed, once it is all in place, the hook included where there is one.
  def record_connection
    unless mcp_registered && cli_installed && skill_installed && hook_installed == installs_hook?
      transaction do
        update!(mcp_registered: true, cli_installed: true, skill_installed: true, hook_installed: installs_hook?)
        track_event :connected, particulars: { agent: name, scopes: access_tokens.active.order(:id).last&.scopes, folder: config_dir.present? }
      end
    end
  end

  # Testar agora: the registration must be Brain's, as Brain writes it now, and its token file the owner's alone; then the
  # server it names answers a read through it (Harness::Probe).
  def probe(url:)
    refuse_when_taken
    server = server(url:)
    state = registration.state(server)
    raise Harness::Refused.new(PROBE_REFUSALS.fetch(state)) unless state == :present
    raise Harness::Refused.new(:probe_token) unless token_file.state == :present

    result = Harness.machine.run([ server.command, *server.args ], env: Harness.machine.environment.merge(agent.environment(config_dir:)),
      timeout: Harness::Machine::PROBE_TIMEOUT, stdin: Harness::Probe::INPUT)
    Harness::Probe.judge(result)
  end

  private
    def refuse_while_running
      if (words = busy)
        raise Brain::Error::Validation.new(words, field: "agent")
      end
    end

    def refusal_of
      yield
      nil
    rescue Harness::Refused => refused
      refused
    end

    # The undo's faces word Brain's errors, and know nothing of an agent's files.
    def in_words
      yield
    rescue Harness::Refused => refused
      why = Harness::Kinds.message_for(refused)
      raise Event::Undoable::Refused.new(:agent_files, why, why:, field: "agent")
    end

    # A token it revoked is still its own.
    def issued?(token) = persisted? && access_tokens.exists?(token_digest: AccessToken.digest(token))

    def own_data_folder?(folder)
      own = Harness.machine.data_dir.to_s
      folder == own || File.identical?(folder, own)
    end

    # Only "not there" is gone: a folder closed to Brain may still hold another.
    def there?(folder)
      File.stat(folder).present?
    rescue Errno::ENOENT, Errno::ENOTDIR
      false
    rescue SystemCallError
      true
    end

    # Whether an entry of Brain's here calls another port than this Brain's. The host proves nothing: he may open it by either name.
    def registered_elsewhere?
      entries = registration.reading { |text, format| Brain::ServerName::NAMES.filter_map { format.entry(text, it) } }.select { server(url: REMOVAL_URL).ours?(it) }
      entries.any? { port_of(it["args"].each_cons(2).to_h["--url"]) != port_of(Harness.machine.base_url) }
    end

    def port_of(url)
      URI.parse(url.to_s).port
    rescue URI::InvalidURIError
      nil
    end

    # Desconectar's work on the files, judged before the first of them changes (pitfall 303). With nothing to say whose they are, all that
    # is there stays for a second press; what he allowed goes, as taking a permission back is the safe side.
    def leave_files
      another = taken_by_another?
    rescue Harness::Refused => refused
      refused = Harness::Refused.new(:token_unread, path: refused.path) unless refused.path == registration.path
      Removal.new(refusals: { rules_file: refusal_of { withdraw_every_rule }, **parts_left.index_with(refused) }.compact, unread: true)
    else
      if another
        Removal.new(another:)
      else
        telling_what_was_his { { rules_file: refusal_of { withdraw_every_rule }, **remove_installed(strict: false) }.compact }
      end
    end

    # The block takes parts away, and answers the refusals.
    def telling_what_was_his
      registered, before = mcp_registered, parts_here
      refusals = yield
      after = parts_here
      changed = before.select { |part, (state, _)| state == :changed && after[part].first == :missing }.transform_values(&:last)
      state, path = after[:server]

      Removal.new(refusals:, changed:, skills: skill_folders, own_server: (path if registered && state == :foreign))
    end

    # How each part that Brain put in this agent's files stands, against what Brain writes, with its file.
    def parts_here
      hook = hook(url: registered_url)
      {
        server: [ state_of { server_state }, registration.path ],
        **(hook ? { hook: [ state_of { hook.settings.state(hook) }, hook.settings.path ], script: [ state_of { hook.script.state }, hook.script.path ] } : {})
      }
    end

    # The parts of Brain's that are there. A file that does not read holds one only if Conectar had put it there.
    def parts_left
      states = parts_here.transform_values(&:first)
      here = ->(part, installed) { states[part].in?(%i[ present changed ]) || (installed && states[part] == :unreadable) }

      [ (:server if here.(:server, mcp_registered)), (:hook if here.(:hook, hook_installed) || here.(:script, hook_installed)),
        :token_file, (:skill if skill_folders.any?) ].compact
    end

    # What the event says stayed (its line's variants).
    def kept_word(removal)
      kept = removal.refusals.keys
      if removal.another then "another"
      elsif kept.include?(:rules_file) then "rules"
      elsif rules_aside? then "aside"
      elsif removal.unread then "unread"
      elsif removal.his? && (kept - [ :token_file ]).empty? then "yours"
      else KEPT_WORDS[kept.sort]
      end
    end

    def state_of
      yield
    rescue Harness::Refused
      :unreadable
    end

    # Of the names Brain's server may have here: one that is his, or how the name it has now stands.
    def server_state
      states = registration.states(Brain::ServerName::NAMES.map { server(url: registered_url, name: it) })
      (%i[ changed present ] & states).first || registration.state(server(url: registered_url))
    end

    # Whether Brain may have written in the agent's home: a flag, a token still live, or a job that stopped partway (each
    # of Conectar's steps writes before the flags do). A folder Brain never wrote in is left unread, so an owner's config
    # that is a link, or that does not parse, never stops a folder change before the first Conectar.
    def traces?
      persisted? && (connected? || access_tokens.active.exists? || runs.reject(&:finished?).any?)
    end

    # What he allowed the agent may be all that a Desconectar left.
    def to_disconnect? = traces? || (persisted? && rules_file.held.any?)

    # What Desconectar and a moved config folder take away, each part finding nothing to do when it is already gone. A
    # server of Brain's name that is not this harness's stays where it is (Registration#unregister). `strict` stops at the first
    # part the home refuses (a move must not leave Brain's files behind); otherwise each part is tried on its own, and
    # the refusals of those that stayed are answered by part.
    def remove_installed(strict:)
      INSTALLED_PARTS.each_with_object({}) do |part, refusals|
        remove_part(part)
      rescue Harness::Refused => refused
        raise if strict

        refusals[part] = refused
      end
    end

    def remove_part(part)
      case part
      when :server then Brain::ServerName::NAMES.each { registration.unregister(server(url: REMOVAL_URL, name: it)) }
      when :hook then hook&.uninstall
      when :token_file then token_file.remove
      when :skill then [ skill, *skills_of_other_names ].each(&:uninstall)
      end
    rescue Brain::Cli::Failure
      raise Harness::Refused.new(:skill)
    end

    def home
      Harness.machine.home
    end

    def registration
      agent.registration(home:, config_dir:)
    end

    def token_file
      Harness::TokenFile.new(slug:, home:)
    end

    def server(url:, name: server_name)
      Harness::Registration::Server.new(command: Harness.machine.command, url:, token_file: token_file.path, name:)
    end

    # The installer of its skill, with the extensions' skills he said yes to that are still as he was shown them, and those
    # of the extensions that ship with Brain: what Conectar writes is what he said yes to, and what is read back is any that
    # is on, since `brain skill install` writes them too.
    def skill(consented = consented_skills, official: Extension::Skills.official, name: server_name)
      Brain::Cli::SkillInstall.new(agent: agent.skill_agent, home: home.root, root: agent.skills_root(home:, config_dir:), name:,
        official:, extensions: Extension::Skills.files(consented))
    end

    # What an install of Brain's left under the name it does not have now.
    def skills_of_other_names
      (Brain::ServerName::NAMES - [ server_name ]).map { skill(name: it) }.select(&:traces?)
    end
end
