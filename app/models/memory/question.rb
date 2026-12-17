# A question to Brain, classified the way Brain 2's router did (route.py `classify`, spec/05 §4): deterministic, from
# regular expressions and the records, never the LLM. It says whether the question is about the records (a code that
# exists, the words of state and time, a person, a project's or goal's title), which records and people it names, and
# whether it asks for the exact words (the literal signal). The router reads it to choose its legs and their caps.
#
#   Memory::Question.new("o que está atrasado com a Mari-demo?").record?   # => true, people: [marina-demo]
class Memory::Question
  # The words of state and time, in Portuguese and Spanish: the question is a sum over the records, not a text.
  STATE_WORDS = Regexp.new("\\b(?:" + [
    "atrasad\\p{Word}*", "prazo\\p{Word}*", "venc\\p{Word}*", "pendente\\p{Word}*", "pendências?", "quem deve", "deve ao? mim",
    "bloquead\\p{Word}*", "status", "quando (?:vence|entrega|fica pronto)", "o que falta", "falta fazer", "em aberto", "abertas?",
    "fechad\\p{Word}*", "concluíd\\p{Word}*", "progresso", "andamento",
    "vencid\\p{Word}*", "plazo\\p{Word}*", "pendiente\\p{Word}*", "abiert\\p{Word}*", "cerrad\\p{Word}*", "progreso"
  ].join("|") + ")\\b", Regexp::IGNORECASE)

  # The literal signal: the question asks for the exact words, so the memory leg gives fewer, closer excerpts.
  LITERAL = Regexp.new("\\b(?:" + [
    "exatamente?", "exactamente?", "literal\\p{Word}*", "ipsis", "palavras? (?:exatas?|textuales?|ditas?)",
    "o que (?:foi|se) (?:dito|disse|falou|escreveu|citou)", "na [íi]ntegra", "transcri\\p{Word}+", "trecho (?:exato|literal)",
    "cita\\p{Word}*"
  ].join("|") + ")\\b|\"[^\"]{6,}\"", Regexp::IGNORECASE)

  # A code in any form, current or legacy (A-0146, D-3, G1, P3.2); Codes reads it.
  CODE_TOKEN = /\b([A-Za-z]{1,8})(-?)(\d+(?:\.\d+)?)\b/

  # The records a question's code may name, and where each lives. Any other prefix is not routed: Brain cannot say it
  # exists, and a code it cannot find is never answered (no invented memory).
  RECORDS = {
    "TASK" => "Task", "DEC" => "Decision", "WIN" => "Win", "PROP" => "Proposal", "ASK" => "Question", "GOAL" => "Goal",
    "PROJ" => "Project"
  }.freeze

  # A question of at most this many words may name a bare one-letter code (G1, P2): in a longer one, without the words
  # of state, it is more often a priority (P1 in Jira) than a record.
  SHORT = 5

  # A word must be this long to name a person, and this long to count towards a title; a title this short is not looked
  # for; and a single word this long names the title alone.
  NAME_WORD = 3
  TITLE_WORD = 5
  TITLE_MIN = 6
  STRONG_WORD = 8

  WORD = /[\p{Word}-]{#{NAME_WORD},}/

  attr_reader :text, :codes, :people, :why

  def initialize(text)
    @text = text.to_s
    @codes, @people, @why = [], [], nil
    classify
  end

  # The question is about the records: the record leg answers it.
  def record?
    codes.any? || people.any? || state?
  end

  def state?
    STATE_WORDS.match?(text)
  end

  def literal?
    LITERAL.match?(text)
  end

  private
    def classify
      if (@codes = existing(named_codes)).any?
        @why = :code
      elsif state?
        @why = :state
        scan_people_and_titles
      else
        scan_people_and_titles
      end
    end

    # Each code the question names, once, in its current form. A bare one-letter code (G1) counts only in a short
    # question or one with the words of state; written with a dash (A-0146) it always counts.
    def named_codes
      short = text.split.size <= SHORT

      text.scan(CODE_TOKEN).filter_map do |prefix, dash, number|
        bare = prefix.size == 1 && dash.empty?
        next if bare && !(short || state?)

        Codes.parse(bare && prefix.upcase.in?(%w[ G P ]) ? "#{prefix}#{number}" : "#{prefix}-#{number}")
      end.uniq.select { RECORDS.key?(Codes.split(it).first.split("-").first) }
    end

    def existing(codes)
      codes.select { record_for(it) }
    end

    def record_for(code)
      sequence = Codes.split(code).first
      if Codes::DELIVERABLE_SEQUENCE.match?(sequence)
        Deliverable.find_by(code:)
      else
        RECORDS.fetch(sequence).constantize.find_by(code:)
      end
    end

    # The people the question names by any of their names (one that names two people names neither: Brain never
    # guesses), and the projects and goals whose title it carries: the whole title, or two of its words, or one long one.
    def scan_people_and_titles
      words = text.scan(WORD).uniq
      folded = words.map { Folding.fold(it) }

      @people = folded.filter_map { person_named(it) }.uniq
      titled = plan_nodes.select { strongly_named?(it, folded) }
      if titled.any?
        @codes |= titled.map(&:code)
        @why = :title
      end
      @why ||= :person if @people.any?
    end

    def person_named(word)
      matches = people_by_name[word]
      matches.first if matches&.one?
    end

    # Every name a person answers to, folded, with the people it names; a merged person counts as whoever absorbed them.
    def people_by_name
      @people_by_name ||= Person.includes(:aliases).to_a.each_with_object(Hash.new { |hash, key| hash[key] = [] }) do |person, names|
        person.names.each { |name| names[Folding.fold(name)] |= [ person.survivor ] }
      end
    end

    def plan_nodes
      Goal.order(:id).to_a + Project.order(:id).to_a
    end

    def strongly_named?(node, folded)
      title = Folding.fold(node.title)
      return false if title.size < TITLE_MIN

      in_title = folded.select { it.size >= TITLE_WORD && title.include?(it) }
      Folding.fold(text).include?(title) || in_title.size >= 2 || in_title.any? { it.size >= STRONG_WORD }
    end
end
