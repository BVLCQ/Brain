# What he chose on "Todos os originais", as the address says it, so that the way back, a shared link and a page drawn again give the
# same list: the words, the filters, the filter that is open and how many rows. An address may say anything: what is no text, or no
# number, counts as nothing said.
#
#   choice = Original::Finder::Choice.of(q: "forno", tipo: "meetings,slack")
#   choice.toggle(:person, "marina-demo").to_params
#   # => { aba: "todos", q: "forno", tipo: "meetings,slack", pessoa: "marina-demo" }
class Original::Finder::Choice
  PARAMS = { kind: :tipo, person: :pessoa, project: :projeto, period: :periodo }.freeze
  # One period at a time: a year holds its months.
  SINGLE = %i[ period ].freeze
  PAGE = 50
  MOST_ROWS = 100_000
  MOST_WORDS = 200
  MOST_VALUES = 100

  attr_reader :query, :picked, :open, :rows

  def self.of(params)
    text = ->(name) { params[name].then { it.is_a?(String) ? it.scrub(" ").tr("\0", " ") : "" } }

    new(query: text.(:q).squish.first(MOST_WORDS), open: PARAMS.key(text.(:abre).to_sym), rows: Integer(text.(:mostrar), 10, exception: false),
      picked: PARAMS.transform_values { text.(it).split(",").compact_blank.uniq.first(MOST_VALUES) })
  end

  def initialize(query: "", picked: {}, open: nil, rows: nil)
    @query, @open, @rows = query, open, (rows || PAGE).clamp(PAGE, MOST_ROWS)
    @picked = PARAMS.to_h { |filter, _| [ filter, picked.fetch(filter, []).then { SINGLE.include?(filter) ? it.first(1) : it } ] }
  end

  def [](filter) = picked.fetch(filter)

  def filtered? = picked.values.any?(&:any?)

  def any? = query.present? || filtered?

  # Each of these is another list, so it starts again from the first rows.
  def toggle(filter, value)
    values = if self[filter].include?(value)
      self[filter] - [ value ]
    else
      SINGLE.include?(filter) ? [ value ] : self[filter] + [ value ]
    end

    with(picked: picked.merge(filter => values))
  end

  def keeping(&) = with(picked: picked.to_h { |filter, values| [ filter, yield(filter, values) ] }, rows:)

  def without_words = with(query: "")

  # The same list, with a filter's options in sight, or none's.
  def opening(filter) = with(open: (filter unless filter == open), rows:)

  def showing_more = with(rows: rows + PAGE)

  def to_params
    { aba: "todos", q: query.presence, **PARAMS.to_h { |filter, name| [ name, self[filter].join(",").presence ] }, abre: PARAMS[open]&.to_s,
      mostrar: (rows if rows > PAGE) }.compact
  end

  private
    def with(query: self.query, picked: self.picked, open: self.open, rows: nil)
      self.class.new(query:, picked:, open:, rows:)
    end
end
