# Limites dos agentes (D-14; the owner's pick A of `cfg-limites`, P-24): the switches of what an agent may bring in his name, by subject, and
# beside them what no agent does and what one does alone, which have none.
class Configurations::AgentLimits
  # What is his alone, by the section of Configurações where he does it, if it is one.
  YOURS = { limits: nil, agents: "agents", phones: "phones", extensions: "extensions", folders: nil, backup: "backup", restore: "backup", update: "update", uninstall: "instance",
    import: "instance", checks: "connections", repairs: "health", owner: nil }.freeze
  ALONE = %i[ read tasks close merge facts documents people portfolio focus ask doors extensions ].freeze

  Subject = Data.define(:key, :switches, :on) do
    def title = I18n.t(key, scope: "agent_limits.groups")
    def note = I18n.t(key, scope: "agent_limits.notes", default: nil)
    def total = switches.size
    # `:mixed` with some on and some off: a press then turns all of them on.
    def state = on.zero? ? false : (on == total || :mixed)
  end

  def initialize
    @choices = Preference.current.agent_limits
  end

  def subjects
    @subjects ||= Autonomy::Limits.by_group.map { |key, switches| Subject.new(key:, switches:, on: switches.count { on?(it) }) }
  end

  def on?(switch) = switch.on?(@choices)
  def on = subjects.sum(&:on)
  def total = subjects.sum(&:total)

  # Nobody brings anything yet, but what he leaves here holds for the first.
  def agentless? = Harness.connected.none? && AccessToken.active.none?

  def yours = YOURS.map { |key, section| [ key, Nav::SETTINGS.find { it.key == section } ] }
end
