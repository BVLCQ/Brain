# What Brain knows of one opportunity's one-pager, worked out from the runs of the door, the oldest first (Doors::OnePager), as of its folder
# (Doors::Folder::Standing): only a look says what is there.
class Doors::OnePager::Standing
  # `state` is Doors::OnePager::Place's; `id` the Doc Brain knows; `detail` the Detalhamento he last approved; `seen_at` when an agent last looked;
  # `known_at` when one last saw a Doc, or created one.
  # `suggestions` are the ones Brain left in its Docs (Doors::OnePager::Suggestions).
  # `looked` is the last look that could say something.
  attr_reader :state, :id, :detail, :seen_at, :known_at, :suggestions, :looked

  # What Brain wrote in a Doc: when, the payload it came from, the text it left in each line of the Resumo, by its key, the ones it was sent to put there since
  # and no look read, and the lines that are his now, with why (Doors::OnePager::APART).
  # `since` has, of each line that is his, the look that first found it so; `was`, of each that is Brain's again, what he was asked of it when it came back.
  # `seen` is what the last look at its lines said of the whole document, if it did; and `upgrade` the last rows Brain was sent to put in it (Doors::OnePager::Upgrade).
  Written = Struct.new(:doc, :at, :content, :lines, :sent, :apart, :since, :was, :seen, :upgrade, keyword_init: true) do
    def text = layout.text
    def seal = Doors::OnePager.seal(text)
    # One of its two tables as it is now.
    def table(name) = content[name].map { |key, label, _| [ key, label, lines[key] ] }

    # The same with some rows more, and those rows taken in. A label may be another in Brain by now: here it is the one that was written.
    def with(adds) = dup.tap { it.content, it.lines = content.merge("body" => Doors::OnePager::Layout.joined(content["body"], adds)), lines.merge(adds.to_h { |key, _, text, _| [ key, text ] }) }
    def take(adds) = with(adds).then { self.content, self.lines = it.content, it.lines }

    # Where the second table begins, by a look: nil unless it ends, and each of its rows the look was asked for and the text in it begin, where Brain counts them. So nothing in it is longer or
    # shorter than what Brain wrote, a blank or a picture included, which the texts do not tell.
    def table_at(look)
      ending = layout.ending
      places = layout.offsets.slice(*look["rows"].keys).map { |key, offset| look["grid"][key]&.then { |table, *found| table if table && found == [ *offset, ending ].map { it + table } } }.uniq
      places.first if places.size == 1
    end
    def fits?(look) = table_at(look).present?

    # Whether rows may go in, by that look: why not, or nil. What a look did not say, the next one does, before anything is written.
    def barred
      if apart.any? then "apart"
      elsif seen.nil? then nil
      elsif seen["settled"] != seal then "edited"
      elsif !seen["clear"] then "remarked"
      elsif !fits?(seen) then "displaced"
      end
    end

    # What a look says of it. The rows Brain was sent to put there are judged first: from then on they are lines as the others.
    def look(doc, rows, attempt)
      upgrade.judge(self, doc, attempt) if upgrade&.pending? && !doc["empty"] && doc.key?("grid") && upgrade.told_by?(doc["rows"])
      doc["rows"].each { |key, found| read(rows.assoc(key), found, attempt) if lines.key?(key) }
      self.seen = (doc if doc.key?("grid"))
    end

    # A line whose text is one of Brain's is Brain's again, whoever wrote it there. What nobody could read stays as it was known.
    def read((key, _label, left, now), found, look)
      return if found == Doors::OnePager::UNREAD

      sent.delete(key)
      if found.is_a?(Integer)
        was[key] = question(key, now) if apart.key?(key)
        lines[key] = [ *left, now ][found]
        [ apart, since ].each { it.delete(key) }
      else
        was.delete(key)
        since[key] ||= look
        apart[key] = found
      end
    end

    # What identifies what he is asked of a line, with the text Brain has for it now: another text, another reason, another Doc, or a line that was Brain's again in between, is another question.
    def question(key, now) = Approval.digest([ doc, key, since[key] || was[key], apart[key] || Doors::OnePager::RESUMED, now ])

    private
      def layout
        title, detail = content.values_at("title", "detail")
        Doors::OnePager::Layout.new("title" => lines[Doors::OnePager::TITLE] || title, "head" => table("head"), "body" => table("body"), "detail" => detail)
      end
  end

  class << self
    # Each opportunity's, by its code: of the ones the door ever had to do with, whatever the folder.
    def all(door, code = nil, runs: Doors::OnePager::Sending.runs(door))
      payloads = runs.order(:id).map { it.arguments["payload"] }.index_by { Approval.digest(it) }
      return {} if payloads.empty?

      rows = EgressEntry.door_runs.where(door:, payload_digest: payloads.keys).includes(:attempt).order(:id)
      # The name of its file is changed by a send of the folder's (J-08).
      renamed = Doors::Folder::Renaming::Names.left(door, code)
      rows.group_by { payloads[it.payload_digest]["code"] }.transform_values { |runs| new(runs.map { [ it, payloads[it.payload_digest] ] }, renamed:) }
    end

    def of(door, code) = all(door, code, runs: Doors::OnePager::Sending.runs(door, code)).fetch(code) { new([]) }
  end

  def initialize(runs, renamed: {})
    @renamed = renamed
    @state, @created, @places, @texts = "none", Set.new, {}, Set.new
    @empties, @asked_to_write, @unsettled = {}, {}, Set.new
    @written, @suggestions = {}, Doors::OnePager::Suggestions.new
    runs.each do |run, payload|
      case run.kind
      when Doors::OnePager::LOOK then look(run, payload)
      when Doors::OnePager::TEXT then wrote(run, payload)
      when Doors::OnePager::ROWS then changed(payload)
      when Doors::OnePager::SUGGESTION then @suggestions.ask(run, payload)
      else ask(run, payload) if payload["act"] == Doors::OnePager::MAKE
      end
    end
  end

  def there? = state == "there"
  def empty? = state == "empty"
  # Whether the one that is there is one Brain created: any other is not Brain's to undo, nor to write in.
  def mine? = (there? || empty?) && @created.include?(id)
  # The digest of what Brain left in it, and of nothing while no look ever saw a text there: the one asked for may not have gone in.
  def seal
    empty? && !texted?(id) || @written[id].nil? ? Doors::OnePager.empty_seal : Doors::OnePager.seal(@written[id].text)
  end
  # The lines of the Resumo Brain wrote in the one that is there: what it left in each, one text, or two while nobody knows if the last writing went in.
  def lines = there? && mine? && texted?(id) && @written[id] ? @written[id].lines.to_h { |key, text| [ key, [ text, @written[id].sent[key] ].compact.uniq ] } : {}
  # When Brain wrote the one that is there, its Detalhamento with it.
  def written_at = (@written[id].at if lines.any?)
  # The lines of it that are his now, and why.
  def apart = lines.any? ? @written[id].apart : {}
  def question(key, now) = @written[id].question(key, now)
  # The lines that are as Brain left them again, and were his when he left them as they are (`left`, DoorSetting#lines_left): each with what he was asked then. They stay so until he says
  # that Brain may take them up again.
  def resumed(code, left) = lines.any? ? @written[id].was.select { |key, was| left[[ code, key ]].to_h.values_at("question", "kept").include?(was) } : {}
  # Whether Brain was sent to change the Resumo and no look says since if it did.
  def in_doubt? = lines.values.any?(&:many?) || adding?
  # The same, of rows it was sent to put there; and the last of those, with what was found of them.
  def adding? = lines.any? && upgrade&.pending? == true
  def upgrade = @written[id]&.upgrade
  # The second table as Brain wrote it, `[key, label, text]`, and where the last look found that it begins.
  def tables = lines.any? ? %w[ head body ].index_with { |name| @written[id].table(name) } : {}
  def table_at = @written[id].table_at(@written[id].seen)
  # Why no row may go in the one that is there, by what is known now, or nil.
  def barred
    if in_doubt? then "doubt"
    elsif suggestions.unread?(id) then "suggested"
    else @written[id].barred
    end
  end
  # Whether a look ever saw a text in this Doc: one that is empty since then was emptied by somebody, and is his.
  def texted?(doc) = @texts.include?(doc)
  # Whether Brain may still write in the empty one that is there.
  def writable? = empty? && mine? && !texted?(id)
  # Whether Brain asked for a text in this Doc and nothing says if it went in: an empty one may be empty because he emptied it. Only the revision of
  # before says that it did not go in: the Docs API gives the same one only for a Doc nobody changed.
  def unsettled?(doc = id) = !texted?(doc) && (@unsettled.include?(doc) || @asked_to_write.key?(doc))
  # Whether the last look read there the text his yes was to.
  def same? = there? && @same == true
  # Where Brain created it, and what it last called it.
  def place = @places[id]&.then { @renamed[id] ? it.merge("name" => @renamed[id]) : it }
  # Whether one was asked for and nothing read since says whether it was created.
  def unsure? = @asked.present?

  private
    def look(run, payload)
      return unless run.attempt&.ok?

      place = Doors::OnePager.place(run.attempt.report, id)
      run.attempt.report["docs"].each { settle(it) }
      @suggestions.read(run)
      @seen_at, @looked = run.attempt.created_at, run.attempt.id
      # The look of the yes that asked for it, which does not find it, does not say that it is not there: Drive's search may be late.
      return if place.state == "none" && @asked == run.approval_id

      @state, @id, @same, @asked = place.state, place.id, place.same, nil
      @known_at = @seen_at unless place.state == "none"
      run.attempt.report["docs"].each { |doc| @written[doc["id"]]&.look(doc, Doors::OnePager.read_rows(payload), run.attempt.id) if doc["rows"] }
    end

    def changed(payload)
      written = @written[payload["doc"]] or return
      if payload["act"] == Doors::OnePager::UPGRADE then written.upgrade = Doors::OnePager::Upgrade.new(rows: payload["adds"], before: written.seen)
      else written.sent = Doors::OnePager.written(payload).to_h { |key, _, _, now| [ key, now ] }
      end
    end

    def settle(doc)
      if doc["empty"] == false then @texts << doc["id"]
      elsif doc["empty"]
        before = @asked_to_write[doc["id"]]
        @unsettled << doc["id"] if @asked_to_write.key?(doc["id"]) && (before.nil? || before != doc["revision"])
        @asked_to_write.delete(doc["id"])
        @empties[doc["id"]] = doc["revision"]
      end
    end

    def ask(run, payload)
      @asked, @detail = run.approval_id, payload["detail"]
      return unless (made = run.attempt&.report.to_h["written"]&.first)

      @created << made
      @empties[made] = run.attempt.report["revision"]
      @places[made] = payload.slice("root", "folder", "name")
      @id, @known_at = made, run.attempt.created_at
    end

    # From here on the Doc is empty, or has this text, whatever the agent answered.
    def wrote(run, payload)
      @detail = payload["detail"]
      doc = run.attempt&.report.to_h["filled"] || id
      @unsettled << doc if @asked_to_write.key?(doc)
      @asked_to_write[doc] = @empties[doc]
      return unless @created.include?(doc)

      lines = (payload["head"] + payload["body"]).to_h { |key, _, text| [ key, text ] }
      @written[doc] = Written.new(doc:, at: run.created_at, content: payload.slice(*Doors::OnePager::CONTENT), lines: { Doors::OnePager::TITLE => payload["title"], **lines }, sent: {}, apart: {}, since: {}, was: {})
    end
end
