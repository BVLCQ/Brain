# The suggestions Brain left in one opportunity's one-pager (Doors::OnePager::SUGGEST), worked out from the runs of the door as the rest of what it knows of it
# (Doors::OnePager::Standing). Each is known by the digest of its text: a look says of a digest what became of it, never a word of what is in the document.
class Doors::OnePager::Suggestions
  # `lines` is what he said yes to, and `state` what became of it, by the looks:
  #
  #   asked     an agent was sent to leave it, and no look ever found it there
  #   waiting   it is there as a suggestion
  #   missing   it was there as a suggestion, and the last look did not find it: the agent may have left it out
  #   refused   nor did the look after that one: one he took in and edited before any look counts as refused too
  #   in        it was seen as a suggestion, and its text is in the document
  #   direct    its text is in the document, and no look ever saw it as a suggestion: he took it in, or the agent wrote it straight in
  #   removed   it was so, and is there no more
  #
  # `apart` says what the first look after the writing found changed that his yes was not to: the `text` of the document, or its `others`, the suggestions in it. `judged` is the yes that look was under.
  Left = Struct.new(:doc, :lines, :state, :approval, :at, :before, :apart, :judged, :again) do
    def seen? = state.in?(%w[ waiting missing refused in ])
    # Whether there is something for him to do about it, or to look at. Of one that went straight in he is told until the look after the one that found it.
    def open? = state.in?(%w[ asked waiting missing ]) || (state == "direct" && !again)
    # Whether a look still asks for it: a refused one that is there after all is not refused.
    def watched? = state != "in"
    # Whether it is not simply what he approved.
    def amiss? = state == "direct" || apart.present?
  end

  def initialize = (@left, @last = {}, {})

  def ask(run, payload)
    doc, lines = payload.values_at("doc", "suggestion")
    @left[[ doc, self.class.seal(lines) ]] = Left.new(doc:, lines:, state: "asked", approval: run.approval_id, at: run.created_at, before: @last[doc])
  end

  # A Doc in the trash, or with no text, says nothing of what was in it.
  def read(run)
    run.attempt.report["docs"].each do |doc|
      next if doc["suggestions"].nil? || doc["trashed"] || doc["empty"]

      doc["suggestions"].each { |seal, found| @left[[ doc["id"], seal ]]&.then { turn(it, found, doc, run.approval_id) } }
      @last[doc["id"]] = doc
    end
  end

  def of(doc) = @left.values.select { it.doc == doc }
  # Whether one was sent there and no look could read the document since: what else changed in it is still to be told.
  def unread?(doc) = of(doc).any?(&:before)
  # The ones he refused in another one-pager of the opportunity. Of one that was missing there no look will say more.
  def refused_before(doc) = @left.values.select { it.doc != doc && it.state.in?(%w[ refused missing ]) }
  def one(doc, lines) = @left[[ doc, self.class.seal(lines) ]]
  # What the looks under this yes were the first to find, of the ones another yes sent.
  def news(doc, approval) = of(doc).select { it.judged == approval && it.approval != approval && it.amiss? }

  # Why this text is not left in this document, or nil.
  def bar(doc, lines)
    seal = self.class.seal(lines)
    return "refused" if refused_before(doc).any? { self.class.seal(it.lines) == seal }

    one(doc, lines)&.state&.then { it unless it.in?(%w[ asked removed ]) }
  end

  def self.seal(lines) = Doors::OnePager.seal(lines.join("\n"))

  private
    def turn(one, found, doc, approval)
      one.apart, one.judged, one.before = changed(one, found, doc), approval, nil if one.before
      one.again = one.state == "direct"
      one.state = case found["at"]
      when "suggested" then "waiting"
      when "text" then one.seen? ? "in" : "direct"
      else { "waiting" => "missing", "missing" => "refused", "direct" => "removed" }.fetch(one.state, one.state)
      end
    end

    # What was suggested before the writing is all there still, and this text once beside it, wherever the two meet; and nothing else of the document moved. A text that is in the
    # document by now changed it, so of that one only the suggestions say something.
    def changed(one, found, doc)
      others = found["at"] == "suggested" ? found["rests"] : [ doc["suggested"] ]
      [ *("text" if found["at"] != "text" && doc["settled"] != one.before["settled"]), *("others" if others.exclude?(one.before["suggested"]) || doc["struck"] != one.before["struck"]) ]
    end
end
