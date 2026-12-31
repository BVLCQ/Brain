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
  # The points of a plan node or a person in common.
  SAME_DELIVERABLE, SAME_PROJECT, SAME_PERSON = 0.15, 0.1, 0.05
  # How far below a threshold a score still rounds up to it, with room for the order the weights were summed in.
  ROUNDING = 0.0051

  # What is compared of a task, or of one about to be opened (no code yet). People are slugs.
  Profile = Data.define(:code, :title, :link, :project, :deliverable, :people) do
    def initialize(title:, code: nil, link: nil, project: nil, deliverable: nil, people: [])
      super(code:, title: title.to_s, link: link.presence, project: project.presence, deliverable: deliverable.presence,
        people: Array(people).map(&:to_s).to_set)
    end
  end

  class << self
    # The index of every task's title. Counting the stems again for each page grew with every task ever opened, so the last one
    # is kept, beside the very titles it was made from: SQLite hands them over as one text, and an index is given only to titles
    # that are its own, byte by byte. Nothing has to say when a title changes, so nothing can forget to. One that changes while
    # they are read leaves nothing kept: the second look goes past the query cache, which would answer as the first did.
    def of_all
      titles = all_titles
      last = @of_all
      return last.last if last && last.first == titles

      new(Task.pluck(:title), stems: last&.last&.known_stems).tap { |index| @of_all = [ titles, index ].freeze if Task.uncached { all_titles } == titles }
    end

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
      def all_titles = Task.pick(Arel.sql("group_concat(hex(title))"))

      def telling?(word)
        STOPWORDS.exclude?(word) && GENERIC.exclude?(word) && word.size > 1 && !word.match?(/\A[0-9]+\z/)
      end
  end

  # The rarity of each stem is counted over every task's title: open, closed, dropped and merged alike. Each title's
  # stems are kept for the scan, which compares every open task with every other (DuplicatePair::Scan): read once
  # per title, not once per pair. `stems` are those an index before this one read, by title.
  def initialize(titles, stems: nil)
    @size = titles.size
    @frequencies = Hash.new(0)
    @known_stems = titles.to_h { [ it, stems&.dig(it) || self.class.stems(it) ] }
    @weights = {}

    titles.each { |title| @known_stems[title].each { @frequencies[it] += 1 } }
  end

  attr_reader :known_stems

  # A rare stem in common weighs more than a common one.
  def weight(stem)
    @weights[stem] ||= Math.log((@size + 1) / (@frequencies[stem] + 0.5)) + 0.1
  end

  # The pairs of `profiles`, in their order, that may score `threshold` or more: every pair, unless the threshold is above
  # APART, when only those that share a title stem or a link, or where one cites the other, can reach it (P2-15). Of those that
  # share only stems, the ones whose points add up to it: the words that say why are written for the few that are left (P10-04).
  def pairs(profiles, threshold:)
    return profiles.combination(2).to_a if threshold <= APART

    stems, holders = profiles.map { stems_of(it.title) }, Hash.new { |hash, key| hash[key] = [] }
    totals = stems.map { weigh(it) }

    profiles.each_with_index.with_object([]) { |(profile, index), found|
      shared = Hash.new(0.0)
      stems[index].each { |stem| holders[stem].each { shared[it] += weight(stem) } }
      near = shared.filter_map { |other, common| other if points(profiles[other], profile, common, totals[other] + totals[index] - common) >= threshold - ROUNDING }

      cited = profile.title.scan(TASK_REF)
      near |= cited.flat_map { holders[[ :code, it ]] }
      near |= holders[[ :cited, profile.code ]] if profile.code
      near |= holders[[ :link, profile.link ]] if profile.link
      near.each { found << [ it, index ] }

      [ *stems[index], *cited.uniq.map { [ :cited, it ] }, ([ :code, profile.code ] if profile.code), ([ :link, profile.link ] if profile.link) ]
        .compact.each { holders[it] << index }
    }.sort.map { |first, second| [ profiles[first], profiles[second] ] }
  end

  # Those of `profiles` that may score `threshold` or more beside this one, as `pairs` finds them.
  def near(probe, profiles, threshold:)
    return profiles if threshold <= APART

    own = stems_of(probe.title)
    profiles.select do |profile|
      common = weigh(own & stems_of(profile.title))
      (profile.link && profile.link == probe.link) || cites?(probe, profile) ||
        (common.positive? && points(probe, profile, common, weigh(own | stems_of(profile.title))) >= threshold - ROUNDING)
    end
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
      @known_stems[title.to_s] || self.class.stems(title)
    end

    # What a pair that neither shares a link nor cites the other scores, before it is rounded.
    def points(a, b, common, union)
      score = (union.zero? ? 0.0 : common / union) + plan_points(a, b)
      if a.people.empty? || b.people.empty? then score
      else a.people.intersect?(b.people) ? score + SAME_PERSON : score * 0.5
      end
    end

    def plan_points(a, b)
      if a.deliverable && a.deliverable == b.deliverable then SAME_DELIVERABLE
      elsif a.project && a.project == b.project then SAME_PROJECT
      else 0
      end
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
      case points = plan_points(a, b)
      when SAME_DELIVERABLE then [ score + points, why + [ reason(:same_deliverable, deliverable: a.deliverable) ] ]
      when SAME_PROJECT then [ score + points, why + [ reason(:same_project, project: a.project) ] ]
      else [ score, why ]
      end
    end

    # The same subject with different people is a candidate, never a refusal on its own.
    def add_people(score, why, these, those)
      if these.empty? || those.empty?
        [ score, why ]
      elsif (common = these & those).any?
        [ score + SAME_PERSON, why + [ reason(:people, people: common.sort.join(", ")) ] ]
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
