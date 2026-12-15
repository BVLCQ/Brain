# How a plan node is doing (Brain 2's model.project_health, K-01): a level and the one reason behind it, in PT-BR. A
# project computes its own (Project::Trackable); a goal takes its worst project's and names it in `from`.
class Health < Data.define(:level, :reason, :from)
  # Worst first: the order a goal picks its projects' worst level by.
  LEVELS = %w[ em-risco travado atencao em-dia concluido congelado depois fechado ].freeze

  def initialize(level:, reason:, from: nil)
    super
  end

  def label
    I18n.t(level, scope: "planning.health.levels")
  end
end
