# The live job that makes an opportunity's one-pager in its folder on his Drive, or puts it in the trash (Doors::OnePager), for an extension's door. It
# goes as a folder's does (Doors::Folder::Sending), one at a time with them: the look before, always, and the look after, which decides.
#
# One yes asks for the Doc once, and for its text once. One that was created and is still empty is finished by the same run taken up again, when
# nobody was asked to write in it yet, or by his next yes. Once a look saw a text in it, an empty one was emptied by him, and Brain writes nothing back.
#
# The Resumo of one that is there changes by a yes of its own (Doors::OnePager::SYNC), once under it, and all its lines or none; and so do the rows a new version brought go in (Doors::OnePager::UPGRADE). A suggestion is left in it by another
# (Doors::OnePager::SUGGEST), once under it too, and one that he refused is not left again.
class Doors::OnePager::Sending < Doors::Sending
  RUN, WORDS = "page_send", "doors.one_pager.sending"

  class << self
    # Whether this Doc is one the door recorded as it created it: only in that one it writes, and only that one goes to the trash.
    def created?(door, doc) = Doors::Attempt.where(kind: Doors::OnePager::KIND).written_there(door, [ doc ]).any?

    # What would keep it from leaving now, before he is asked for a yes.
    def refuse_unready(setting, payload)
      known = Doors::OnePager::Standing.of(setting.door, payload["code"])
      refuse busy if busy
      Doors::AgentRun.refuse_unready(setting, Doors::OnePager::KIND)
      case payload["act"]
      when Doors::OnePager::TRASH
        refuse words(:unrecorded) unless created?(setting.door, payload["doc"])
        refuse words(:rows_first) if known.in_doubt?
      when Doors::OnePager::SYNC
        refuse words(:rows_unrecorded) unless created?(setting.door, payload["doc"])
        refuse words(:rows_too_long) unless Doors::AgentRun.fits?(payload.merge("revision" => "x" * 200), kind: Doors::OnePager::ROWS)
      when Doors::OnePager::UPGRADE
        refuse words(:rows_unrecorded) unless created?(setting.door, payload["doc"])
        refuse words(:rows_too_long) unless payload["sent"] || Doors::AgentRun.fits?(payload.merge("revision" => "x" * 200, "table" => 10**7), kind: Doors::OnePager::ROWS)
      when Doors::OnePager::SUGGEST
        refuse words(:rows_unrecorded) unless created?(setting.door, payload["doc"])
        # What else changed is told by the suggestions of before: one more would be taken for the agent's.
        refuse words(:rows_first) if known.adding? && payload["suggestion"]
        refuse_suggestion(known, payload) if payload["suggestion"]
      else
        # The longest of its turns, with an id as long as any.
        refuse words(:too_long) unless Doors::AgentRun.fits?(payload.merge("doc" => "x" * 64), kind: Doors::OnePager::TEXT)
        refuse words(:unsure_unshown) if !payload["unsure"] && known.unsure?
      end
      refuse words(:unsettled_unshown) if !payload["unsettled"] && known.unsettled?
    end

    private
      def refuse_suggestion(known, payload)
        doc, lines = payload.values_at("doc", "suggestion")
        known.suggestions.bar(doc, lines)&.then { refuse words(it, scope: "doors.one_pager.sending.suggestion_barred") }
        refuse words(:suggestion_unshown) if !payload["unsure"] && known.suggestions.one(doc, lines)&.state == "asked"
        refuse words(:suggestion_too_long) unless Doors::AgentRun.fits?(payload.merge("revision" => "x" * 200), kind: Doors::OnePager::SUGGESTION)
      end

      # A yes only to look at whether the rows went in is to the Resumo's check, and not to more rows.
      def record_asked(setting, payload, **provenance) = setting.record_page_asked(payload["code"], act: payload["sent"] ? Doors::OnePager::SYNC : payload["act"], **provenance)
  end

  private
    def act
      case @payload["act"]
      when Doors::OnePager::MAKE then make(look)
      when Doors::OnePager::SYNC then sync(look)
      when Doors::OnePager::UPGRADE then upgrade(look)
      when Doors::OnePager::SUGGEST then suggest(look)
      else trash(look)
      end
    end

    # Once an agent was sent to put rows there, his yes writes nothing more, and Brain may lack none by now: what is left of it is a look.
    def refuse_what_changed = upgrading? && began? ? (fail_with :later if later?) : super

    # Once an agent was sent to write, the texts of the Resumo may have moved on: what goes is what he approved.
    def stands?(now) = now.slice(*what_stands) == @payload.slice(*what_stands) && (began? || (untold(now).empty? && (upgrading? || said(now) == said(@payload))))

    def what_stands
      return %w[ act root folder code name doc ] if syncing? || (suggesting? && began?)
      return %w[ act root folder code name doc suggestion ] if suggesting?
      return %w[ act root folder code name doc body adds sent ] if upgrading?
      return %w[ act root folder code name doc seal ] unless making?

      began? ? %w[ act root folder code ] : [ *%w[ act root folder code name ], *Doors::OnePager::CONTENT ]
    end

    # What each line of the Resumo is to say: which of Brain's own texts is there now, the look tells.
    def said(payload) = payload["rows"]&.map { it.values_at(0, 1, 3) }

    # What Brain knows now that he did not read before this yes, and that would have been said to him.
    def untold(now) = now.slice(*Doors::OnePager::WARNINGS).to_a - @payload.to_a

    def making? = @payload["act"] == Doors::OnePager::MAKE
    def syncing? = @payload["act"] == Doors::OnePager::SYNC
    def upgrading? = @payload["act"] == Doors::OnePager::UPGRADE
    def suggesting? = @payload["act"] == Doors::OnePager::SUGGEST
    def in_doubt = { Doors::OnePager::MAKE => :cut_short, Doors::OnePager::SYNC => :rows_unknown, Doors::OnePager::UPGRADE => :upgrade_unknown, Doors::OnePager::SUGGEST => :suggestion_unknown }.fetch(@payload["act"], :trash_unknown)

    # By the id it was created under too: Drive's search may not have it yet.
    def look_again
      created = Doors::Attempt.where(approval: @approval, kind: Doors::OnePager::KIND).filter_map { it.report["written"]&.sole }.last
      run(look: true, rest: created ? @payload.merge("doc" => created) : @payload)
    end

    def make(seen)
      place = place_in(seen)
      return finish(place) if place.there?

      fail_with place.state unless place.state.in?(%w[ none empty ])
      return write(create) if place.state == "none"

      reason = closed(place)
      fail_with reason if reason
      write(place.id)
    end

    # Why Brain does not write in the empty one that is there, or nil.
    def closed(place)
      if !self.class.created?(@door, place.id) then :empty_unknown
      elsif known.texted?(place.id) then :emptied
      elsif place.remarks.nil? then :uncounted
      elsif place.remarks then :remarked
      end
    end

    # What is said of the empty one Brain was sent to write in: that the text did not go in, or that nobody knows.
    def left_empty(doc) = known.unsettled?(doc) ? :unsettled : :unwritten
    def known = Doors::OnePager::Standing.of(@door, @payload["code"])

    # The one creation under this yes: the id of the Doc, empty.
    def create
      fail_with :unknown if asked?(Doors::OnePager::KIND)

      refuse_what_changed
      created = run(more: true)
      return created.report["written"].sole if created.ok?

      # Whatever the agent said, a look tells what is there.
      seen = look_again
      place = place_in(seen) if seen.ok?
      raise Run::Failure, "#{created.message} #{words(:unknown)}" if place.nil? || place.state == "none"
      fail_with place.state unless place.state == "empty"
      place.id
    end

    def write(doc)
      fail_with :empty_unknown unless self.class.created?(@door, doc)
      fail_with left_empty(doc) if asked?(Doors::OnePager::TEXT)

      refuse_what_changed
      written = run(turn: Doors::OnePager::TEXT, rest: @payload.merge("doc" => doc), more: true)
      seen = look_again
      fail_with :unknown_text unless seen.ok?

      place = place_in(seen)
      return finish(place) if place.there?
      fail_with place.state unless place.state == "empty"
      raise Run::Failure, [ (written.message unless written.ok?), words(closed(place) || left_empty(place.id)) ].compact.join(" ")
    end

    # What is there: the one Brain made, which goes on Fontes, or one that was there. Right after Brain wrote, its text is what he approved, or he is told.
    def finish(place)
      return words(:already) unless self.class.created?(@door, place.id)
      fail_with :differs if asked?(Doors::OnePager::TEXT) && !place.same

      list_sources(place.id)
      words(place.same ? :made : :still_there)
    end

    # The door's own two sources (spec/06 §7): the folder he gave, and this one-pager. They are only listed: one he turned off stays off, and one he took
    # off Fontes does not come back.
    def list_sources(doc)
      extension = DoorSetting.find_by!(door: @door).extension
      { "drive" => @payload["root"], "drive-doc" => doc }.each do |kind, key|
        Source.list_for_door(@door, kind:, key:, extension:) unless Source.taken_off?(kind, key)
      end
    end

    # Every line he said yes to is still as Brain left it, or nothing is written: his yes was to all of them. One that reads what he approved already is not
    # written again: what somebody commented on it stays.
    def sync(seen)
      lines = lines_in(seen)
      return told(lines) if in_step?(lines)
      # It was asked for once under this yes: what the look says is what became of it.
      raise Run::Failure, part_way(lines) if began?

      kept = lines.slice(*writing).reject { |_, found| found.is_a?(Integer) }
      raise Run::Failure, [ words(:rows_kept), *not_as_left(kept) ].join(" ") if kept.any?
      revision = seen.report["docs"].find { it["id"] == @payload["doc"] }["revision"] || fail_with(:rows_no_revision)

      refuse_what_changed
      written = run(turn: Doors::OnePager::ROWS, rest: @payload.merge("revision" => revision, "watched" => @payload["watched"] + writing.select { now?(it, lines) }), more: true)
      seen = look_again
      fail_with :rows_unknown unless seen.ok?

      lines = lines_in(seen)
      return told(lines) if in_step?(lines)
      raise Run::Failure, [ (written.message unless written.ok?), part_way(lines) ].compact.join(" ")
    end

    # What a look says of each line.
    def lines_in(seen) = doc_in(seen)["rows"]

    # What a look says of the one-pager, once it is the very one, where it was, and has a text.
    def doc_in(seen)
      place = place_in(seen)
      out_of_reach place.state == "none" ? :rows_gone : place.state unless place.state.in?(%w[ there empty ])
      out_of_reach :rows_another unless place.id == @payload["doc"]
      out_of_reach :emptied if place.state == "empty"

      seen.report["docs"].find { it["id"] == @payload["doc"] }
    end

    def out_of_reach(reason) = raise(Run::Failure, [ words(reason), (words(suggesting? ? :suggestion_asked : :rows_asked) if began?) ].compact.join(" "))

    def writing = @writing ||= Doors::OnePager.written(@payload).map(&:first)
    def now?(key, lines) = lines[key] == @payload["rows"].assoc(key)[2].size
    def in_step?(lines) = writing.all? { now?(it, lines) }

    # That it is as he approved, or was only looked at, and the lines he was not asked about that are his now, or that nobody could read.
    def told(lines)
      fail_with :rows_unread, rows: named(lines) if lines.values.all?(Doors::OnePager::UNREAD)

      [ words(writing.empty? ? :rows_checked : :rows_synced), *not_as_left(lines) ].join(" ")
    end

    # What became of each line, once an agent was sent to write: nothing here denies a writing the look does not deny.
    def part_way(lines)
      read = lines.slice(*writing).select { |_, found| found.is_a?(Integer) }
      into, out = read.partition { |key, _| now?(key, lines) }.map(&:to_h)
      return words(:rows_unwritten) if out.size == writing.size

      [ *(words(:rows_in, rows: labels(into)) if into.any?), *(words(:rows_out, rows: labels(out)) if out.any?), *not_as_left(lines) ].join(" ")
    end

    # Of these lines, those that are his now, and those nobody could read, each with why; the ones he left as they are ask nothing of him.
    def not_as_left(lines)
      his, unread = lines.select { |_, found| found.in?(Doors::OnePager::APART) }, lines.select { |_, found| found == Doors::OnePager::UNREAD }
      answered, asked = his.partition { |key, _| answered?(key) }.map(&:to_h)
      [ *(words(:rows_apart, rows: named(asked)) if asked.any?), *(words(:rows_left, rows: labels(answered)) if answered.any?), *(words(:rows_unread, rows: named(unread)) if unread.any?) ]
    end

    # Whether what he is asked of a line that is his now is what he answered by leaving it as it is.
    def answered?(key)
      answer = DoorSetting.find_by!(door: @door).lines_left[[ @payload["code"], key ]] or return false
      known.then { it.apart.key?(key) && it.question(key, @payload["rows"].assoc(key)[3]) == answer["question"] }
    end

    def labels(lines) = lines.keys.map { label_of(it) }.to_sentence
    def named(lines) = lines.map { |key, why| "#{label_of(key)} (#{I18n.t(why, scope: "doors.one_pager.apart")})" }.to_sentence
    def label_of(key) = @payload["rows"].assoc(key)[1]

    # Rows go in only where the look found the whole document as Brain left it. They are sent once under this yes: from then on, and with a yes only to look, a look says what became of them.
    def upgrade(seen)
      doc = doc_in(seen)
      return upgraded if began? || @payload["sent"]

      reason = known.barred
      raise Run::Failure, Doors::OnePager.barred(reason) if reason
      doc["revision"] || fail_with(:rows_no_revision)

      refuse_what_changed
      written = run(turn: Doors::OnePager::ROWS, rest: @payload.merge("revision" => doc["revision"], "table" => known.table_at), more: true)
      seen = look_again
      fail_with :upgrade_unknown unless seen.ok?

      doc_in(seen)
      upgraded(said: (written.message unless written.ok?))
    end

    # What the first look after the writing found, in its own words: a later one may find what somebody did since, and says that it was found before.
    def upgraded(said: nil)
      found = known.upgrade
      fail_with :upgrade_unknown if found.nil? || found.pending?

      before = words(:upgrade_told) if found.judged != known.looked
      told = [ before, (said unless found.went_well?), *found.words ].compact.join(" ")
      found.went_well? || (found.apart.empty? && @payload["sent"]) ? told : raise(Run::Failure, told)
    end

    # One is left only where the look found neither it nor its text. It was sent once under this yes: from then on a look says what became of it. What the look is the first to find amiss
    # of one an earlier yes sent is said before anything is written beside it.
    def suggest(seen)
      doc = doc_in(seen)
      return left if began?

      news = known.suggestions.news(@payload["doc"], @approval.id).map { words(:suggestion_earlier, what: amiss(it)) }
      raise Run::Failure, [ *news.uniq, words(:suggestion_held) ].join(" ") if news.any?
      return words(:suggestion_checked) unless @payload["suggestion"]

      found = doc["suggestions"][Doors::OnePager::Suggestions.seal(@payload["suggestion"])]
      return words(found["at"], scope: found["whole"] ? "doors.one_pager.sending.suggestion_there" : "doors.one_pager.sending.suggestion_within") unless found["at"] == "out"
      doc["revision"] || fail_with(:rows_no_revision)

      refuse_what_changed
      written = run(turn: Doors::OnePager::SUGGESTION, rest: @payload.merge("revision" => doc["revision"]), more: true)
      seen = look_again
      fail_with :suggestion_unknown unless seen.ok?

      doc_in(seen)
      left(said: (written.message unless written.ok?))
    end

    # It is there as a suggestion, and the rest of the document is as it was before an agent was sent to write, or he is told what is not so. A send taken up again
    # may find it answered since.
    def left(said: nil)
      one = known.suggestions.one(@payload["doc"], @payload["suggestion"])
      return words(one.state == "waiting" ? :suggestion_left : answered(one)) if one.seen? && !one.amiss?

      raise Run::Failure, [ said, amiss(one) ].compact.join(" ")
    end

    # What is not as he approved of one that was sent, each thing in its own words.
    def amiss(one)
      where = case one.state
      when "direct" then :suggestion_direct
      when "waiting" then :suggestion_there_too
      when "in", "missing", "refused" then answered(one)
      else one.apart.any? ? :suggestion_not_there : :suggestion_not_in
      end
      [ where, *one.apart.map { { "text" => :suggestion_text_changed, "others" => :suggestion_others }.fetch(it) } ].map { words(it) }.join(" ")
    end

    def answered(one) = one.state == "in" ? :suggestion_taken : :suggestion_gone

    def trash(seen)
      reason = staying(seen)
      return words(:out) if reason == :gone
      fail_with reason if reason
      # It went once under this yes: one that is there now, he put back.
      fail_with :trash_unknown if began?

      refuse_what_changed
      # The agent takes out the very text that was looked at: one typed since keeps it there.
      written = run(more: true, rest: @payload.merge("revision" => seen.report["docs"].find { it["id"] == @payload["doc"] }["revision"]))
      seen = look_again
      fail_with :trash_unknown unless seen.ok?

      staying(seen) == :gone ? words(:out) : raise(Run::Failure, [ (written.message unless written.ok?), words(:still) ].compact.join(" "))
    end

    def place_in(seen) = Doors::OnePager.place(seen.report, @payload["doc"])
    def staying(seen) = Doors::OnePager.staying(seen.report, @payload["doc"])
end
