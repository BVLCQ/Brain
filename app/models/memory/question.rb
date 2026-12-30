# A question to Brain, classified the way Brain 2's router did (route.py `classify`, spec/05 §4): deterministic, from
# regular expressions and the records, never the LLM. It says whether the question is about the records (a code that
# exists, the words of state and time, a person, a project's or goal's title), which records and people it names, and
# whether it asks for the exact words (the literal signal). The router reads it to choose its legs and their caps.
#
#   Memory::Question.new("o que está atrasado com a Mari-demo?").record?   # => true, people: [marina-demo]
class Memory::Question
  # The question asks for a list and not of one thing, by how it is made: it says "o que", "quais", "quem" or "algo", opens with
  # "que…" or "tem…", or speaks of tasks, matters and dates as many.
  LIST = Regexp.union(/\b(?:[dn]?o\s?que|oq|quais|quem|algo|alg(?:o|um|uma|uns|umas|uem)|tudo|nada|cuales|quien(?:es)?|lo\s+que)\b/,
    /\A\W*(?:(?:em|de|com)\s+)?que\s+(?!dia\b|data\b|fecha\b|horas?\b)/, /\A\W*(?:tem|ha|existem?|sobrou|hay)\b/,
    /\b(?:pendencias|tarefas|prazos|coisas|itens|vencimentos|compromissos|afazeres|demandas|tareas|plazos)\b/,
    /\b(?:os|as)\s+(?:mais\s+)?(?:atrasad|vencid|pendente|abert)/)

  # The owner speaking of what is his: "as minhas tarefas", "o que eu tenho pendente", "para mim".
  # "Vê pra mim quando…", before anything is asked, is only who is to be told.
  # "Na minha empresa" and "o meu time" are not whose a thing is.
  OWN = /\b(?:(?:meus?|minhas?)(?!\s+(?:empresa|equipe|time|pessoal|setor|area|#{Workplace::WORDS.join("|")})\b)|eu|(?:para|pra)\s+mim|comigo|mis?|yo|conmigo)\b/

  TO_ME = /\b(?:para|pra)\s+mim\b/

  # The literal signal: the question asks for the exact words, so the memory leg gives fewer, closer excerpts.
  LITERAL = Regexp.new("\\b(?:" + [
    "exatamente?", "exactamente?", "literal\\p{Word}*", "ipsis", "palavras? (?:exatas?|textuales?|ditas?)",
    "o que (?:foi|se) (?:dito|disse|falou|escreveu|citou)", "na [íi]ntegra", "transcri\\p{Word}+", "trecho (?:exato|literal)",
    "cita\\p{Word}*"
  ].join("|") + ")\\b|\"[^\"]{6,}\"", Regexp::IGNORECASE)

  # The documents the knowledge bank holds (spec/05 §2), as a question asks for one, folded: "o que diz o manual do forno?". "A guia"
  # is a tax form, where "o guia" and "la guía" are a guide. What else it takes for one is in ADR-0013's amendment.
  DOCUMENT = Regexp.union(
    /(?<!\ba |\bda |\bna |\bas |\bdas |\bnas |\bpela |\buma |\bessa |\bnossa |\bminha )\bguias?\b(?!-)/,
    /\b(?:documentos?|manua(?:ls?|is|les)|playbooks?|livros?|apostilas?|cartilhas?|procedimentos?|regulamentos?)\b(?!-)/,
    /\b(?:libros?|procedimientos?|reglamentos?|documents?|guides?|books?|handbooks?)\b(?!-)/
  )

  # A question of state asks for a document only when it says the answer is in one: "o que diz o manual sobre o prazo?", "pelo
  # manual, qual o prazo?", "o que o nosso manual diz sobre o prazo?".
  SAYS = /(?:diz(?:em)?|dicen?|says?)/
  WHOSE = /(?:(?:os?|as?|el|los|las?|the|this|est[ea]s?|ess[ea]s?)\s+)?(?:(?:noss[oa]s?|meus?|minhas?|seus?|suas?|nuestr[oa]s?|mis?|our|my)\s+)?/
  SAID_IN = /\b(?:#{SAYS}|segundo|conforme|segun|de acordo com|de acuerdo con|according to|pel[oa]s?|n[oa]s?|nest[ea]s?|ness[ea]s?|en|in)\s+#{WHOSE}#{DOCUMENT}|#{DOCUMENT}(?:\s+\S+){0,3}\s+#{SAYS}\b/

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

  # `people` are those it names beyond doubt; the banks are asked with their other names.
  attr_reader :text, :codes, :people, :why

  def initialize(text)
    @text = text.to_s
    @codes, @people, @why, @document = [], [], nil, false
    classify
  end

  # The question is about the records: the record leg answers it.
  def record?
    codes.any? || people.any? || state?
  end

  def state? = state.any? || (state.to_do? && ((state.to_do_last? && own?) || (state.not_owed? ? names.references.any? : named.any? && !state.by_him?)))

  # It denies a state in a way Brain knows it cannot read, so the records are not told (issue #421).
  def unsure? = why == :state && state.unsure?

  # Whom or what it asks about beside a person Brain knows, and Brain holds nothing of: "da Marina-demo e do contador".
  def missing = why == :state && !unsure? ? subject.missing : []

  # What it asks of the records: which are late, whether one is, which are not, when one is due, which are done, or how the open ones are.
  def asks
    if state.late? then list? || subject.empty? ? :which_late : :late
    elsif state.on_time? && !state.done? then :on_time
    elsif state.due? then :due
    elsif state.done? then :done
    else :open
    end
  end

  def due? = state.due?

  def list? = LIST.match?(folded)

  # It asks about nobody and nothing, so what it asks for is anyone's. A person Brain does not know, and a code that names no
  # record, are things it asks about.
  def general?
    codes.empty? && !whose? && subject.empty?
  end

  # It says whose the thing is: a person it names, a name two people share, or the owner himself.
  def whose? = named.any? || own?

  # What it asks about, without the people it names.
  def subject
    @subject ||= Subject.new(words, named: names.places, held:, list: list?, left_out: left_out.places)
  end

  # It asks of one thing it names, late or parked or not, and for no list.
  def one_thing? = state? && !list? && !subject.empty?

  # Whether a record is of all that the question asks about: the thing, and whoever it is of. One with no owner, as a deliverable
  # whose project has none, is the owner's.
  def about?(record)
    subject.in?(record.title) && of?(record.title, owner_of(record)) && !leaves_out?(record)
  end

  # Whether it says to leave this record out. Of one thing, "o gás não é meu" only says something of it.
  def leaves_out?(record)
    left_out.items.any? { (list? || !it.denied) && of_item?(record, it) }
  end

  # Whether it speaks of this record, or of any, as of something he may not want.
  def doubts?(record) = left_out.doubted.any? { of_item?(record, it) }
  def doubts_any? = why == :state && left_out.doubted.any?

  def leaves_out_any? = left_out.items.any?

  def literal?
    LITERAL.match?(text)
  end

  # Whether it asks for a document, which is when the knowledge bank is asked though the memory bank said nothing.
  def document? = @document

  private
    def classify
      @document = DOCUMENT.match?(folded) && (!state? || SAID_IN.match?(folded))

      if (@codes = existing(named_codes.values.uniq)).any? && (@codes -= codes_left_out).any?
        @why = :code
      elsif state?
        @why = :state
        scan_people_and_titles
      else
        scan_people_and_titles
      end
    end

    # Each code the question names, in its current form, by how it is written there. A bare one-letter code (G1) counts only in a
    # short question or one with the words of state; written with a dash (A-0146) it always counts.
    def named_codes
      short = text.split.size <= SHORT

      @named_codes ||= text.scan(CODE_TOKEN).filter_map do |prefix, dash, number|
        bare = prefix.size == 1 && dash.empty?
        next if bare && !(short || state?)

        code = Codes.parse(bare && prefix.upcase.in?(%w[ G P ]) ? "#{prefix}#{number}" : "#{prefix}-#{number}")
        [ Folding.fold("#{prefix}#{dash}#{number}"), code ] if code && RECORDS.key?(Codes.split(code).first.split("-").first)
      end.to_h
    end

    # The codes it only says to leave out: "tirando a TASK-0901, …".
    def codes_left_out
      words.each_index.group_by { named_codes[words.folded[it]] }.filter_map { |code, places| code if code && places.all? { left_out_at?(it) } }
    end

    def left_out_at?(place) = left_out.places.include?(place) && (list? || left_out.items.none? { it.denied })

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

    # The people the question names, and the projects and goals whose title it carries: the whole title, or two of its words, or
    # one long one.
    def scan_people_and_titles
      asked = asked_text
      said = asked.scan(WORD).uniq.map { Folding.fold(it) }

      @people = names.people - left_out.people
      titled = plan_nodes.select { strongly_named?(it, said, Folding.fold(asked)) }
      if titled.any?
        @codes |= titled.map(&:code)
        @why = :title
      end
      @why ||= :person if @people.any?
    end

    # Without what it leaves out and where he works, which name no project or goal of the list he asks for.
    def asked_text
      aside = left_out.places | (state? ? subject.workplace : [])
      aside.empty? ? text : (words.each_index.to_a - aside.to_a).map { words[it] }.join(" ")
    end

    # As he meant to write it, the slips of a letter put right, and the same without case and accents, where the words of state are
    # looked for.
    def meant = @meant ||= Spelling.right(text, held:)
    def folded = @folded ||= Folding.fold(meant)

    def state = @state ||= State.new(folded, list: list?)

    def words = @words ||= Words.new(meant.gsub(Subject::PUT_ASIDE, "tirando \\1").gsub(Subject::WITH_HIM, "comigo").gsub(Subject::ASIDE, " , "))

    def held = @held ||= Held.new

    def names = @names ||= Names.new(words, held:)

    def left_out = @left_out ||= LeftOut.new(words, references: names.references, list: list?)

    # Those it asks for, without those it leaves out or names in doubt.
    def named = @named ||= names.references.reject { left_out.include?(it) }

    # With somebody else named, "meu" says whose the thing is no more: "quando o Caio-demo entrega o meu orçamento?".
    def own?
      return @own if defined?(@own)
      @own = named.empty? && !left_out.owner? && OWN.match?(told_to_him? ? folded.sub(TO_ME, " ") : folded)
    end

    def told_to_him?
      before = folded[TO_ME] && $~.pre_match
      before.present? && [ LIST, State::WHEN, State::WORDS, State::DUE ].none? { it.match?(before) }
    end

    def of?(title, owner)
      if own?
        owner.nil? || owner.owner?
      else
        named.empty? || named.any? { it.in?(title, owner || self.owner) }
      end
    end

    # What it leaves out by a code is that record, and what is of that project, goal or deliverable.
    def of_item?(record, item)
      if (codes = item.things.filter_map { named_codes[it.first] }).any?
        nodes = coded_nodes(codes)
        record.code.in?(codes) || record.try(:deliverable_id).in?(nodes[:deliverables]) || (record.is_a?(Project) ? record.id : record.try(:project_id)).in?(nodes[:projects])
      else
        item.of?(held.forms_in(record.title), owner_of(record) || owner)
      end
    end

    def coded_nodes(codes)
      (@coded_nodes ||= {})[codes] ||= { deliverables: Deliverable.where(code: codes).ids,
        projects: Project.where(code: codes).or(Project.where(goal: Goal.where(code: codes))).ids }
    end

    def owner = @owner ||= Person.find_by(owner: true)
    def owner_of(record) = record.is_a?(Deliverable) ? record.project.owner : record.try(:owner)

    def plan_nodes
      Goal.order(:id).to_a + Project.order(:id).to_a
    end

    def strongly_named?(node, said, asked)
      title = Folding.fold(node.title)
      return false if title.size < TITLE_MIN

      in_title = said.select { it.size >= TITLE_WORD && title.include?(it) }
      asked.include?(title) || in_title.size >= 2 || in_title.any? { it.size >= STRONG_WORD }
    end
end
