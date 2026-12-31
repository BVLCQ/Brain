# Limites dos agentes (D-14; the owner's pick A of `cfg-limites`, P-24): the switches of what an agent may bring in his name, by subject, those
# he changed, what one that was off refused, and beside them what no agent does and what one does alone, which have none.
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
    # What the search finds a switch of it by: its name, what each way means and the subject, folded as he types it.
    def words(switch) = Folding.fold([ switch.name, switch.when_on, switch.when_off, title ].join(" "))
  end

  # Something with no switch, which the search finds too, so that he reads why: `section` is where he does it, if it has a page.
  Fixed = Data.define(:what, :more, :section) do
    def words = Folding.fold([ what, more, (I18n.t(section.label) if section) ].compact.join(" "))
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

  def switch(key) = switches[key]

  def changed?(switch) = on?(switch) != switch.starts_on?
  def changed = switches.values.select { changed?(it) }
  # The keys of those he changed that no switch has now: of an extension that is off, which would have them again once on, or gone.
  def absent = @choices.keys - switches.keys

  def refusals = @refusals ||= Refusals.new(self)

  # What waits for him among what was refused, in the words of the page, of Visão geral and of Agentes; nil when nothing does.
  def refused = (I18n.t("agent_limits.refused", count: refusals.waiting) if refusals.waiting.positive?)

  # Nobody brings anything yet, but what he leaves here holds for the first.
  def agentless? = Harness.connected.none? && AccessToken.active.none?

  # What has no switch, by block: what is his alone, and what an agent does alone.
  def fixed = { yours: YOURS.map { |key, section| row(:yours, key, section) }, alone: ALONE.map { row(:alone, it) } }

  private
    def switches = @switches ||= subjects.flat_map(&:switches).index_by(&:key)

    def row(block, key, section = nil)
      said = ->(part) { I18n.t(part, scope: "agent_limits.#{block}.rows.#{key}", default: nil) }
      Fixed.new(what: said.(:what), more: said.(:more), section: (Nav::SETTINGS.find { it.key == section } if section))
    end
end
