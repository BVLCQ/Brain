# The words of what Brain holds open: the titles of the open tasks, the deliverables to come, the goals and the projects. Read once a
# question needs them, which most do not.
class Memory::Question::Held
  # Whether a title has the word.
  def include?(word) = Memory::Question::Subject.forms(word).any? { forms.include?(it) }

  # Whether a title has it as a common word, in small letters, and not as a name.
  def common?(word) = Memory::Question::Subject.forms(word).any? { common.include?(it) }

  private
    def titles = @titles ||= Task.active.pluck(:title) + Deliverable.pending.pluck(:title) + Goal.pluck(:title) + Project.pluck(:title)
    def words = @words ||= titles.flat_map { it.scan(Memory::Question::Words::TOKEN) }.uniq
    def forms = @forms ||= words.reject { Memory::Question::Subject::GENERIC.include?(Folding.fold(it)) }.flat_map { Memory::Question::Subject.forms(it) }.to_set
    def common = @common ||= words.grep(/\A\p{Ll}/).flat_map { Memory::Question::Subject.forms(it) }.to_set
end
