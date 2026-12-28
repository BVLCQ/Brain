# The ranking of a recall leg (spec/05 §4), ported from Brain 2's recall_rank.py: client side, with no network and no
# LLM, and the day injectable so tests are deterministic. Each result gets its fact's class (a state decays with age;
# a preference, an identity or a decision keeps its weight), its date and provenance, whether it is anchored to a source,
# and a contradiction status: two results that give one subject's predicate different values are both kept, the newer
# one `vale` and the older `supercedado`, and so is a result something explicitly superseded (a decision that another
# replaced). Then grounded results first, standing values before superseded ones, then by the decayed score.
module Memory::Ranking
  # A result to rank: its reference (any id the bank gave it), its text, the code it cites, the date its fact is as of
  # (a Date or an ISO date in a String), its score in its bank, and what is known about it beforehand: its provenance,
  # its tags, its class, and the references it explicitly supersedes.
  Item = Data.define(:ref, :text, :code, :on, :score, :prov, :tags, :fact_class, :supersedes) do
    def initialize(text:, ref: nil, code: nil, on: nil, score: nil, prov: nil, tags: [], fact_class: nil, supersedes: [])
      super(ref:, text: text.to_s, code:, on:, score:, prov:, tags: Array(tags), fact_class:, supersedes: Array(supersedes))
    end
  end

  # An item ranked: what the ranking learned of it, and its score with its age counted.
  Ranked = Data.define(:item, :fact_class, :on, :prov, :grounded, :decay, :score, :status, :superseded_by, :conflict_key) do
    def superseded? = status == "supercedado"
  end

  DECAY_CLASSES = %w[ estado config compromisso ].freeze
  PERENNIAL_CLASSES = %w[ preferencia identidade decisao ].freeze
  CLASSES = (DECAY_CLASSES + PERENNIAL_CLASSES).freeze

  # Brain 2's default half-life of a fact that decays, in days (`memory.recall_half_life_days`).
  HALF_LIFE = 45

  # The most a result's age takes from its score, however old it is. Brain 2 multiplied the two, so any difference in how
  # close two results are was gone with enough days, and an unrelated decision came before the document that answered (#367).
  # Taken away instead, and bounded, age never puts a result before one that is closer to the question by more than this.
  # It is under the least that a right document was ahead of the nearest wrong one in the 13 recorded answers (from 0.007 to
  # 0.161, P5-10i), so it settles only what the question itself does not. With 0.05, three of
  # those 13 were lost as the documents aged, to two that never do, since their words read as decisions (class_of_words).
  AGE_WEIGHT = 0.005

  PROVENANCES = %w[ doc observado declarado ].freeze

  # The canonical predicates, the most specific first.
  PREDICATES = {
    /\b(?:prazo|vencimento|data\s+limite|entrega\s+em|due)\b/i => "prazo",
    /\b(?:dono|respons[aá]vel|owner|atribu[ií]do\s+a)\b/i => "dono",
    /\b(?:status|estado|situa[cç][aã]o|etapa|est[aá]gio|fase)\b/i => "status",
    /\b(?:local|endere[cç]o|lugar|sede|unidade|sala)\b/i => "local",
    /\b(?:config(?:ura[cç][aã]o)?|modo|engine|modelo|provedor|provider|porta|url|banco)\b/i => "config",
    /\b(?:hor[aá]rio|hora(?:s)?|turno|expediente|almo[cç]o|janela)\b/i => "horario",
    /\b(?:valor|pre[cç]o|custo|or[cç]amento|limite|teto|meta|peso|nota)\b/i => "valor"
  }.freeze

  ISO_DATE = /(\d{4}-\d{2}-\d{2})/
  ENTITY_CODE = /\b((?:TASK|DEC|WIN|PROP|MSG|PUB|FOCUS|PROC|OPP|ASK|FB)-\d{3,}|GOAL-\d+|PROJ-\d+(?:\.\d+)?)\b/i
  TAG_ENTITY = /\A(?:proj|goal|pessoa|area|proc|opp|task):(.+)\z/i
  COLON_VALUE = /\A\s*(?::|=|->|→)\s*(.+)\z/
  COPULA_VALUE = /\A\s*(?:(?:d[oae]s?|n[oae]s?|sobre)\s+[^\s:=→|;]+(?:\s+[^\s:=→|;]+){0,3}\s+)?
    (?:[eé]|eh|foi|ficou(?:\s+em)?|ser[aá]|est[aá](?:\s+em)?|passou\s+(?:a\s+ser|para)|mudou\s+para|alterad[oa]\s+para|definid[oa]\s+como)\s+(.+)\z/ix
  CLAUSE_END = /(?:\n|;|\||—|\.\s|\.\z)/
  PREFIX_STOPWORDS = %w[
    o a os as um uma uns umas de do da dos das em no na nos nas para por com sem sobre entre ate e ou que
    decidimos vamos precisa precisamos ficou esta foi tem
  ].freeze
  VALUE_MAX = 120

  extend self

  # The items, enriched, marked and in order. Nothing is dropped.
  def rank(items, half_life: HALF_LIFE, today: Current.today, supersedes: {})
    marks = contradictions(items, supersedes:)

    ranked = items.each_with_index.map do |item, index|
      anchor = anchor(item)
      fact_class = fact_class(item)
      decay = decay(fact_class, anchor[:on], half_life:, today:)
      mark = marks[index]

      Ranked.new(item:, fact_class:, on: anchor[:on], prov: anchor[:prov], grounded: anchor[:grounded], decay:,
        score: (base_score(item) - AGE_WEIGHT * (1 - decay)).round(6), status: mark[:status], superseded_by: mark[:superseded_by], conflict_key: mark[:conflict_key])
    end

    ranked.each_with_index.sort_by { |result, index| [ result.grounded ? 0 : 1, result.superseded? ? 1 : 0, -result.score, index ] }.map(&:first)
  end

  # The fact's class: the one given, else read from its code, its tags, then its words; a state by default.
  def fact_class(item)
    explicit = fold(item.fact_class)
    return explicit if CLASSES.include?(explicit)

    code = fold(item.code)
    tags = item.tags.map { fold(it) }
    text = fold(item.text)

    if code.start_with?("profile/") || code.include?("/profile/")
      [ code, text, *tags ].any? { it.include?("prefer") } ? "preferencia" : "identidade"
    elsif code.include?("dec-")
      "decisao"
    elsif code.include?("task-") || code.include?("focus-")
      "compromisso"
    elsif code.start_with?("config/") || code.include?("/config/")
      "config"
    else
      class_of_tags(tags) || class_of_words(text) || "estado"
    end
  end

  # The date the fact is as of, its provenance (`sem-fonte` when nothing says it), and whether it cites a source.
  def anchor(item)
    code = item.code.to_s.strip.presence&.then { it unless it == "?" }
    on = [ item.on, code ].lazy.filter_map { iso_date(it) }.first

    { on:, prov: provenance(item, code) || "sem-fonte", grounded: code.present? }
  end

  # What the fact keeps of its freshness, from 1 to 0: halved every `half_life` days of its age, for a class that decays.
  def decay(fact_class, on, half_life: HALF_LIFE, today: Current.today)
    return 1.0 if PERENNIAL_CLASSES.include?(fact_class) || !half_life.to_f.positive? || on.nil?

    age = (today - on).to_i
    age.positive? ? 0.5**(age / half_life.to_f) : 1.0
  end

  # The subject, predicate and value the text states, folded, or three empty strings: read with no LLM, and only from
  # text shaped like a statement (`PROJ-1 local: galeria`, `o prazo da TASK-0002 mudou para …`).
  def statement(item)
    text = item.text.split.join(" ")
    return [ "", "", "" ] if text.empty?

    PREDICATES.each do |pattern, predicate|
      text.to_enum(:scan, pattern).map { Regexp.last_match }.each do |match|
        tail = text[match.end(0)..]
        next unless (value = COLON_VALUE.match(tail) || COPULA_VALUE.match(tail))

        value = trim(value[1])
        next if value.empty? || value.size > VALUE_MAX

        subject = subject(text, match.begin(0), item)
        next if subject.empty? || value.in?([ subject, predicate ])

        return [ subject, predicate, value ]
      end
    end

    [ "", "", "" ]
  end

  # Each item's contradiction mark ({ status:, superseded_by:, conflict_key: }), by position. `supersedes` maps a
  # superseded reference to what superseded it, as the records say; each item may also name references it supersedes.
  def contradictions(items, supersedes: {})
    marks = items.map { { status: nil, superseded_by: nil, conflict_key: nil } }
    statements = items.map { statement(it) }
    dates = items.map { anchor(it)[:on] }
    refs = items.each_with_index.map { |item, index| ref_of(item, index) }
    ref_sets = items.map { refs_of(it) }

    statements.each_with_index.select { |(subject, predicate, value), _| subject.present? && predicate.present? && value.present? }
      .group_by { |(subject, predicate, _), _| [ subject, predicate ] }.each do |(subject, predicate), group|
        indexes = group.map(&:last)
        next if indexes.map { statements[it][2] }.uniq.size < 2

        ordered = indexes.sort_by { [ dates[it] ? 1 : 0, dates[it].to_s, base_score(items[it]), -it ] }.reverse
        winner = statements[ordered.first][2]
        ordered.each do |index|
          standing = statements[index][2] == winner
          marks[index] = { status: standing ? "vale" : "supercedado", superseded_by: (refs[ordered.first] unless standing), conflict_key: "#{subject}:#{predicate}" }
        end
      end

    pairs = supersedes.filter_map { |old, new| [ old.to_s.strip, new.to_s.strip ] if old.to_s.strip.present? && new.to_s.strip.present? }
    items.each_with_index { |item, index| item.supersedes.each { |old| pairs << [ old.to_s.strip, refs[index] ] if old.to_s.strip.present? } }

    pairs.each do |old, new|
      olds = ref_sets.each_index.select { ref_sets[it].include?(old) }
      news = ref_sets.each_index.select { ref_sets[it].include?(new) }
      corrector = news.any? ? refs[news.first] : new

      olds.each { marks[it] = { status: "supercedado", superseded_by: corrector, conflict_key: marks[it][:conflict_key] || "supersedes:#{old}" } }
      news.each do |index|
        next if marks[index][:status] == "supercedado"

        marks[index] = { status: "vale", superseded_by: nil, conflict_key: marks[index][:conflict_key] || "supersedes:#{old}" }
      end
    end

    marks
  end

  # Brain 2's line for an agent or the hook: `[memória · as of 2026-10-01 · observado · vale] …`, or a clue with no
  # anchor.
  def line(ranked)
    text = ranked.item.text.split.join(" ")

    if ranked.grounded
      status = ranked.status&.then { " · #{it}" }
      I18n.t("memory.line.grounded", on: ranked.on&.iso8601 || I18n.t("memory.line.undated"), prov: ranked.prov, status:, text:)
    else
      I18n.t("memory.line.clue", text:)
    end
  end

  private
    def fold(value)
      Folding.fold(value)
    end

    def base_score(item)
      item.score.nil? ? 1.0 : item.score.to_f
    end

    def class_of_tags(tags)
      tags.each do |tag|
        clean = tag.include?(":") ? tag.split(":", 2).last : tag
        return clean if CLASSES.include?(clean)

        case tag
        when "tipo:decisao" then return "decisao"
        when "tipo:acao", "tipo:foco" then return "compromisso"
        when "tipo:config" then return "config"
        end
      end
      nil
    end

    def class_of_words(text)
      if text.match?(/\b(?:prefir[oa]|prefere|preferencia|gosta de|nao gosta|estilo pessoal)\b/)
        "preferencia"
      elsif text.match?(/\b(?:identidade|perfil|meu papel|cargo:|relacao:)\b/)
        "identidade"
      elsif text.match?(/\b(?:decidimos|decisao|decidido por|ficou decidido)\b/)
        "decisao"
      elsif text.match?(/\b(?:compromisso|combinamos|agendado|reuniao marcada)\b/)
        "compromisso"
      elsif text.match?(/\b(?:configuracao|brain\.toml|recall_hook)\b/)
        "config"
      end
    end

    def iso_date(value)
      return value if value.is_a?(Date)

      if (match = ISO_DATE.match(value.to_s))
        Date.iso8601(match[1])
      end
    rescue Date::Error
      nil
    end

    def provenance(item, code)
      [ item.prov ].map { fold(it) }.find { PROVENANCES.include?(it) } ||
        item.tags.map { fold(it).delete_prefix("prov:") }.find { PROVENANCES.include?(it) } ||
        (provenance_of_path(fold(code), fold(item.text)) if code)
    end

    def provenance_of_path(code, text)
      if code.start_with?("profile/", "planning/", "config/") || code.include?("/documents/") || code.start_with?("documents/")
        "doc"
      elsif code.include?("/notes/") || code.start_with?("notes/")
        "declarado"
      elsif code.start_with?("ledger/")
        PROVENANCES.find { text.include?("[#{it}]") } || "declarado"
      elsif code.start_with?("raw/") || %w[ /meetings/ /slack/ /videos/ /images/ /artifacts/ ].any? { code.include?(it) }
        "observado"
      end
    end

    def trim(tail)
      clause = (match = CLAUSE_END.match(tail)) ? tail[...match.begin(0)] : tail
      fold(clause.gsub(/\A[ \t\r\n.,:;-]+|[ \t\r\n.,:;-]+\z/, ""))
    end

    def subject(text, start, item)
      if (match = ENTITY_CODE.match(text))
        return fold(match[1])
      end

      item.tags.each do |tag|
        match = TAG_ENTITY.match(tag)
        return fold(match[1]) if match && fold(match[1]).present?
      end

      if (subject = subject_of_prefix(text[...start]))
        return subject
      end

      fold(item.code).then { it.start_with?("config/", "profile/") ? it : "" }
    end

    # One or two words before the predicate, stopwords trimmed from both ends, name the subject.
    def subject_of_prefix(prefix)
      tokens = prefix.gsub(/\A[ \t:\-\[\]()]+|[ \t:\-\[\]()]+\z/, "").split.map { it.gsub(/\A[,.:;\[\]()]+|[,.:;\[\]()]+\z/, "") }.compact_blank
      tokens.shift while tokens.any? && PREFIX_STOPWORDS.include?(fold(tokens.first))
      tokens.pop while tokens.any? && PREFIX_STOPWORDS.include?(fold(tokens.last))

      if tokens.size.between?(1, 2)
        candidate = fold(tokens.join(" "))
        candidate if candidate.size >= 2 && tokens.none? { PREFIX_STOPWORDS.include?(fold(it)) }
      end
    end

    def ref_of(item, index)
      [ item.ref, item.code ].map { it.to_s.strip }.find { it.present? && it != "?" } || "item-#{index}"
    end

    def refs_of(item)
      [ item.ref, item.code, item.text ].map { it.to_s.strip }.select { it.present? && it != "?" }.to_set
    end
end
