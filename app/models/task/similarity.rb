# How alike two tasks are, deterministically and without an LLM (G-08), ported from Brain 2's dupes.py: the stems of
# the titles weighted by how rare they are among all tasks, the same link, the same deliverable or project, the
# people in common, and one title citing the other's code. Brain only points out the pairs; whoever opens or reviews
# judges them.
class Task::Similarity
  STRONG = 0.6             # on open: refused, unless the caller judged the candidate
  CANDIDATE = 0.3          # on the scan: from here on a pair waits for a judgement
  RECENT_CLOSED_DAYS = 30  # on open, tasks closed this recently count too ("já foi feito")

  # Brain 2's portfolio.STOPWORDS.
  STOPWORDS = %w[ a o as os de da do das dos e em no na nos nas para pra por com um uma que se ao ou sem mais como ].to_set.freeze
  # Generic verbs: they say little about what is to be done.
  GENERIC = %w[ fazer ver falar conversar sobre pedir enviar mandar checar verificar alinhar definir criar revisar time ].to_set.freeze
  # Stems that say the same thing (generic equivalences only).
  SYNONYMS = { "git" => "githu", "monor" => "repos", "repo" => "repos", "reuni" => "encon", "call" => "encon",
    "docs" => "docum", "plani" => "sheet" }.freeze
  TASK_REF = /\bTASK-\p{Nd}{4,}\b/
  # The most a pair scores with no title stem in common, no link in common and neither citing the other: the same
  # deliverable (0.15) and a person in common (0.05). From above it, a pair shares one of the three.
  APART = 0.2

  # What is compared of a task, or of one about to be opened (no code yet). People are slugs.
  Profile = Data.define(:code, :title, :link, :project, :deliverable, :people) do
    def initialize(title:, code: nil, link: nil, project: nil, deliverable: nil, people: [])
      super(code:, title: title.to_s, link: link.presence, project: project.presence, deliverable: deliverable.presence,
        people: Array(people).map(&:to_s).to_set)
    end
  end

  class << self
    # The first five letters of each telling word: "repositório" and "repositorios" fall together.
    def stems(text)
      Folding.fold(text.to_s.gsub(TASK_REF, " ")).scan(/[a-z0-9]+/)
        .select { telling?(it) }
        .to_set { it[0, 5] }
        .to_set { SYNONYMS.fetch(it, it) }
    end

    # Capped at 1 and rounded to two places as Python's round(): half to even, on the float's exact value.
    def rounded(score)
      [ score, 1.0 ].min.to_r.round(2, half: :even).to_f
    end

    private
      def telling?(word)
        STOPWORDS.exclude?(word) && GENERIC.exclude?(word) && word.size > 1 && !word.match?(/\A[0-9]+\z/)
      end
  end

  # The rarity of each stem is counted over every task's title: open, closed, dropped and merged alike. Each title's
  # stems are kept for the scan, which compares every open task with every other (DuplicatePair.unjudged): read once
  # per title, not once per pair.
  def initialize(titles)
    @size = 0
    @frequencies = Hash.new(0)
    @stems = {}
    @weights = {}

    titles.each do |title|
      @size += 1
      stems_of(title).each { @frequencies[it] += 1 }
    end
  end

  # A rare stem in common weighs more than a common one.
  def weight(stem)
    @weights[stem] ||= Math.log((@size + 1) / (@frequencies[stem] + 0.5)) + 0.1
  end

  # The pairs of `profiles`, in their order, that may score `threshold` or more: every pair, unless the threshold is
  # above APART, when only those that share a title stem or a link, or where one cites the other, can reach it. The scan
  # then scores the few pairs that can, not all n² of them (P2-15: 810 open tasks make 327,645 pairs, 39,704 of
  # which share a stem).
  def pairs(profiles, threshold:)
    return profiles.combination(2).to_a if threshold <= APART

    holders = Hash.new { |hash, key| hash[key] = [] }
    profiles.each_with_index do |profile, index|
      keys = stems_of(profile.title).map { [ :stem, it ] }
      keys << [ :link, profile.link ] if profile.link
      keys << [ :code, profile.code ] if profile.code
      keys.concat(profile.title.scan(TASK_REF).map { [ :code, it ] })
      keys.uniq.each { holders[it] << index }
    end

    holders.each_value.with_object(Set.new) { |indexes, pairs| indexes.combination(2) { pairs << it } }
      .sort.map { |first, second| [ profiles[first], profiles[second] ] }
  end

  # The similarity from 0 to 1 and its reasons, in PT-BR.
  def score(a, b)
    if a.link && a.link == b.link
      [ 1.0, [ reason(:same_link, link: a.link) ] ]
    else
      score_apart(a, b)
    end
  end

  private
    def stems_of(title)
      @stems[title.to_s] ||= self.class.stems(title)
    end

    def score_apart(a, b)
      x, y = stems_of(a.title), stems_of(b.title)
      shared = (x & y).sort
      union = weigh(x | y)
      score = union.zero? ? 0.0 : weigh(shared) / union
      why = shared.any? ? [ reason(:title, stems: shared.join(", ")) ] : []

      score, why = add_plan(score, why, a, b)
      score, why = add_people(score, why, a.people, b.people)
      score, why = score + 0.4, why + [ reason(:cites) ] if cites?(a, b)

      [ self.class.rounded(score), why ]
    end

    # Summed in a fixed order; Array#sum compensates as Python's sum() does.
    def weigh(stems)
      stems.sort.sum { weight(it) }
    end

    def add_plan(score, why, a, b)
      if a.deliverable && a.deliverable == b.deliverable
        [ score + 0.15, why + [ reason(:same_deliverable, deliverable: a.deliverable) ] ]
      elsif a.project && a.project == b.project
        [ score + 0.1, why + [ reason(:same_project, project: a.project) ] ]
      else
        [ score, why ]
      end
    end

    # The same subject with different people is a candidate, never a refusal on its own.
    def add_people(score, why, these, those)
      if these.empty? || those.empty?
        [ score, why ]
      elsif (common = these & those).any?
        [ score + 0.05, why + [ reason(:people, people: common.sort.join(", ")) ] ]
      else
        [ score * 0.5, why + [ reason(:other_people) ] ]
      end
    end

    # "(ver TASK-0052)" in a title: whoever wrote it already linked the two.
    def cites?(a, b)
      (b.code && a.title.scan(TASK_REF).include?(b.code)) || (a.code && b.title.scan(TASK_REF).include?(a.code))
    end

    def reason(key, **interpolations)
      I18n.t(key, scope: "tasks.duplicates.why", **interpolations)
    end
end
