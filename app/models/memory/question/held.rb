# The words of what Brain holds open: the titles of the open tasks, the deliverables to come, the goals and the projects. Read once a
# question needs them, which most do not.
class Memory::Question::Held
  def initialize
    @forms_in, @forms_of = {}, Hash.new { |known, word| known[word] = Memory::Question::Subject.forms(word) }
  end

  # The forms of the words of a title (Subject.title_forms), worked out once a question, each word once however many titles have it.
  def forms_in(title)
    @forms_in[title] ||= begin
      words = title.scan(Memory::Question::Words::TOKEN)
      small = words.any? { Memory::Question::Subject::NAMED_AS_WORDS.key?(it.downcase) }
      small ? Memory::Question::Subject.title_forms(title) : words.flat_map { @forms_of[it] }.to_set
    end
  end

  # Whether a title has the word.
  def include?(word) = Memory::Question::Subject.forms(word).any? { forms.include?(it) }

  # Whether a title has it as a common word, in small letters, and not as a name.
  def common?(word) = Memory::Question::Subject.forms(word).any? { common.include?(it) }

  # Whether a closed title or somebody's name has it.
  def past?(word) = Memory::Question::Subject.forms(word).any? { past.include?(it) }

  private
    def titles = @titles ||= Task.active.pluck(:title) + Deliverable.pending.pluck(:title) + Goal.pluck(:title) + Project.pluck(:title)
    def words = @words ||= titles.flat_map { it.scan(Memory::Question::Words::TOKEN) }.uniq
    def forms = @forms ||= words.reject { Memory::Question::Subject::GENERIC.include?(Folding.fold(it)) }.flat_map { Memory::Question::Subject.forms(it) }.to_set
    def past
      @past ||= (Task.where.not(status: Task::OPEN_STATUSES).pluck(:title) + Person.pluck(:name)).flat_map { it.scan(Memory::Question::Words::TOKEN) }.uniq
        .flat_map { Memory::Question::Subject.forms(it) }.to_set
    end
    def common = @common ||= words.grep(/\A\p{Ll}/).flat_map { Memory::Question::Subject.forms(it) }.to_set
end
