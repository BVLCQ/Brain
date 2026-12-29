# The rows an agent was sent to put in a one-pager that did not have them (Doors::OnePager::UPGRADE), under one yes, and what the first look that could read the document found: the whole of it
# is to be what the look before the writing read, plus exactly these rows. `rows` is as in the payload, and `before` what that look said of the document.
#
#   state   nil while no look says it, "in" once the rows are there, "out" while they are not and the text is as it was, or "other"
#   apart   what is not as he approved: `unmarked` (the text is right, and the marks are not), `text` (the document is not the one of before with these rows) and `others` (the suggestions in it)
#   judged  the look that said so
Doors::OnePager::Upgrade = Struct.new(:rows, :before, :state, :apart, :judged) do
  def initialize(rows:, before:) = super(rows, before, nil, [], nil)

  def pending? = state.nil?
  def went_well? = state == "in" && apart.empty?
  def labels = rows.map { it[1] }
  # Whether a look, by what it said of each line, was asked for these and could read them.
  def told_by?(found) = rows.all? { found.fetch(it[0], Doors::OnePager::UNREAD) != Doors::OnePager::UNREAD }

  # The outcome, each thing in a sentence.
  def words
    first = { "in" => (apart.empty? ? :upgrade_in : nil), "out" => :upgrade_out }[state]
    amiss = { "unmarked" => :upgrade_unmarked, "text" => :upgrade_text, "others" => :upgrade_others }.values_at(*apart)
    [ first, *amiss ].compact.map { Doors::OnePager::Sending.words(it, rows: labels.to_sentence) }
  end

  # `written` is what Brain knows of the document (Doors::OnePager::Standing::Written), which takes the rows that are there now.
  def judge(written, doc, look)
    marked, whole = rows.select { doc["rows"][it[0]].is_a?(Integer) }, written.with(rows)
    entered = doc["settled"] == whole.seal
    out = doc["settled"] == before["settled"] && rows.all? { doc["rows"][it[0]] == "unmarked" }
    as_approved = entered && marked == rows

    self.apart = [ *("unmarked" if entered && !as_approved), *("text" unless out || (entered && (!as_approved || whole.fits?(doc)))), *("others" if doc.values_at("suggested", "struck") != before.values_at("suggested", "struck")) ]
    self.state = out ? "out" : (entered ? "in" : "other")
    self.judged = look
    written.take(entered ? rows : marked)
  end
end
