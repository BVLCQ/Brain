# What Brain registered in the owner's agents, as an uninstall takes it away (P8-20, spec/08 §9): the server, the hook, the token, the rules
# and the skill of each, by the very code of Desconectar (Harness::Connectable#disconnect). What he changed in them goes too, and is named, since
# it would call a program that is gone; a skill he changed, or an entry he made his own, stays. It runs while Brain is still here, since the
# proof of what is this Brain's is in its database.
#
# The files have one path for every Brain of this computer, and a token is one Brain's alone: with another's in the file, all of
# that agent stays and is named. No agent stops the next one, nor the uninstall.
class Uninstall::Agents
  # What `brain auth login` writes for the terminal (bin/brain).
  TERMINAL = %w[ .config brain cli.json ].freeze
  WENT = { server: :went_server, hook: :went_hook, script: :went_script }.freeze

  # What went although it was not as Brain writes it: he may have changed it by hand.
  attr_reader :changed

  # `shared`: another Brain may be on this computer, so a skill with no connection beside it may be that one's.
  def initialize(shared:)
    @shared, @changed = shared, []
  end

  def any? = found.any?
  def names = found.map(&:name)

  # Whether he connected an agent by hand ("Outro agente"), whose config only he knows.
  def by_hand? = AccessToken.for_other_agent.active.exists?

  # Takes everything away, and answers what stayed.
  def call = found.flat_map { leave(it) }

  # The terminal's own authorization, when it is this Brain's.
  def forget_terminal
    own_terminal&.then { |bytes| home.delete(home.join(*TERMINAL), was: bytes) }
    []
  rescue StandardError => error
    Rails.error.report(error, handled: true) unless error.is_a?(Harness::Refused)
    [ Uninstall::Left.new(:terminal, path: terminal_path) ]
  end

  # Whether the terminal's authorization here is this Brain's.
  def terminal?
    own_terminal.present?
  rescue Harness::Refused
    false
  end

  def terminal_path = "~/#{TERMINAL.join("/")}"

  private
    def home = Harness.machine.home

    def own_terminal = home.read(home.join(*TERMINAL))&.then { |bytes| bytes if AccessToken.exists?(token_digest: AccessToken.digest(token_in(bytes))) }

    def found
      @found ||= begin
        saved = Harness.order(:id).select { Harness::Agent[it.agent_kind] }
        fresh = (Harness::Agent::ALL.keys - saved.map(&:slug)).map { Harness.of(it) }
        [ *saved, *fresh ].select { anything?(it) }
      end
    end

    # One whose files cannot be looked at counts: it is tried, and said.
    def anything?(harness)
      harness.anything_installed?
    rescue StandardError
      true
    end

    def leave(harness)
      return [ left(:agent_of_another, harness.name, place_of(harness)) ] if harness.taken_by_another? || (@shared && !harness.persisted?)

      connected, before = harness.mcp_registered, harness.parts_here
      refusals = harness.leave_home
      after, skills = harness.parts_here, harness.skill_folders
      before.each { |part, (state, path)| @changed << left(WENT.fetch(part), harness.name, path) if state == :changed && after[part].first == :missing }

      refusals.except(*(:skill if skills.any?)).values.map { refused(harness, it) } + skills.map { left(:skill_changed, harness.name, it) } +
        [ (refused(harness, Harness::Refused.new(:foreign, path: after[:server].last)) if connected && after[:server].first == :foreign) ].compact
    rescue Harness::Refused => refusal
      [ refused(harness, refusal) ]
    rescue Brain::Error => error
      [ stayed(harness, error.message) ]
    rescue StandardError => error
      Rails.error.report(error, handled: true)
      [ stayed(harness, I18n.t("uninstalls.left.whys.other")) ]
    end

    # In this page's own words: the agents' screen says to try again, and there is no Brain to try with after this.
    def refused(harness, refusal)
      stayed(harness, I18n.t(refusal.reason, scope: "uninstalls.left.whys", default: I18n.t("uninstalls.left.whys.other")), refusal.path || place_of(harness))
    end

    def stayed(harness, why, path = place_of(harness)) = left(:agent_file, harness.name, path, why:)

    def left(key, name, path, **words) = Uninstall::Left.new(key, agent: name, path: written(path), **words)

    def place_of(harness) = harness.agent.base(home:, config_dir: harness.config_dir.to_s)

    def written(path) = path.to_s.sub(/\A#{Regexp.escape(home.root)}(?=\/)/, "~")

    def token_in(bytes)
      said = JSON.parse(bytes)
      said["token"].to_s if said.is_a?(Hash)
    rescue JSON::ParserError
      nil
    end
end
