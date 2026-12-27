# The owner's workplace (issue #368): "o que está atrasado na padaria?" asks what is late, as "na empresa" does, and not about a thing
# called "padaria". It is a word for where one works, or the name his profile gives it ("sócio-padeiro na Forno & Farinha"). The names of
# his areas and of Brain's own pages ("no financeiro", "no planejamento") are places too, while no title of Brain's has the word: one
# that has makes it a thing he keeps, and the list narrows to it.
class Memory::Question::Workplace
  WORDS = %w[ trabalho escritorio firma companhia negocio loja padaria confeitaria cozinha restaurante consultorio estudio atelie fabrica ].freeze
  NAME = /\p{Lu}[\p{Word}-]*(?:\s+(?:(?:&|e|d[aeo]s?)\s+)?\p{Lu}[\p{Word}-]*)*/
  # In his role, what he is "na", "da" or "do".
  IN_ROLE = /(?:\b(?i:n[ao]|d[ao]|em|at)|@)\s*(#{NAME})/

  def initialize(words, held:)
    @words, @held = words, held
  end

  # The place after the last word of the workplace said from here, or nothing.
  def ending(place)
    names.filter_map { |name| place + name.size if @words.folded[place, name.size] == name && (!areas.include?(name) || (place...(place + name.size)).none? { @held.include?(@words[it]) }) }.max
  end

  private
    def names = @names ||= WORDS.map { [ it ] } | company | areas

    def company = Profile.current.role.to_s.scan(IN_ROLE).flatten.map { folded(it) }

    def areas = @areas ||= [ *Area.all.flat_map(&:names), *Nav::CORE.map { I18n.t(it.label) } ].map { folded(it) }.reject(&:empty?)
    def folded(name) = Memory::Question::Words.new(name).folded
end
