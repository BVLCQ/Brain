# Events of Brain's on the owner's calendar, created and taken out by his agent (J-01, spec/06 §3): what a door hands over, the
# tools each turn needs, and what the agent's answer says. The payload is what he approves:
#
#   { "kind" => KIND, "calendar" => "primary", "timeZone" => "America/Sao_Paulo", "visibility" => "private",
#     "from" => …, "to" => …, "create" => [ { "title", "start", "end", "description" } ], "delete" => [ the same, and its "id" ] }
#
# It names the "agent" he read in the gate, by its slug: another would write in the account of another connector, and is refused (Doors::AgentRun).
#
# One of `create` has an "id" too when Brain knows where it left it: it stays, and is written again only if it is gone. One has `"unsure"`
# when an earlier send asked for it and nothing says whether it went in: he reads that before his yes.
#
# Brain's mark is a line of the description that names the record, the event's own times and its title, by its digest, so an event says
# by itself whether it is Brain's and whether it is as Brain wrote it (`own?`): the calendar holds no private field for the connector to set
# (docs/reports/google-connector.md). Nothing without a mark is ever handed over.
#
# A turn looks (`LOOK`: it only reads) or acts (`KIND`: it creates what is asked and takes out what is as Brain left it). One with nobody
# present (`REMOVAL`, Doors::Calendar::Removal) only takes out, and is given no tool that lists his calendar: what others wrote in an
# invitation is not read by an agent that can delete. So it counts nothing, and the look after it does. What
# comes back is kept as ids, marks and seals, never a title: whoever sent an event knows it by its seal. The one exception is a marked event that nobody approved here (`where`). What he touched in it is his,
# whatever he touched, so the agent answers each thing of an event he can change (`MORE`). One it leaves out is not known, and never
# taken for unchanged.
#
# Brain takes out only what it recorded as it wrote it (`written`, in the report of the turn that wrote it): an id that only a look brought
# is never handed over to be deleted, whatever mark it has. So what a look gets wrong costs, at most, events Brain made.
module Doors::Calendar
  KIND, LOOK, REMOVAL = "calendar_events", "calendar_look", "calendar_removal"
  LOOKS, CREATES, DELETES = %w[ list_events get_event ], %w[ list_events create_event get_event ], %w[ list_events get_event delete_event ]
  REMOVES = %w[ get_event delete_event ].freeze
  # What each kind of turn needs in the door's list, by operation.
  KINDS = { KIND => LOOKS | CREATES | DELETES, LOOK => LOOKS, REMOVAL => REMOVES }.freeze

  FIELDS = %w[ title start end description ].freeze
  # What else of an event he can change there and the connector reads back (docs/reports/google-connector.md), by the name the agent
  # answers it with, and whether it is as Brain writes it. The answer of an event Brain wrote has none of these but `visibility`; the
  # reminders of his calendar may come spelled out.
  UNSET = :blank?.to_proc
  MORE = { "visibility" => ->(value) { value.to_s.casecmp?("private") }, "availability" => ->(value) { value.blank? || value.to_s.match?(/\A(availability_)?(busy|opaque)\z/i) },
    "location" => UNSET, "attendees" => UNSET, "recurrence" => UNSET, "meeting" => UNSET, "color" => UNSET, "attachments" => UNSET,
    "reminders" => ->(value) { value.blank? || (value.is_a?(Hash) && value.all? { |name, set| name.to_s.match?(/default/i) ? set == true : set.blank? }) } }.freeze
  # The connector's own names for them, where they differ, in a list of his events that nobody asked by these names (a snapshot).
  RAW = { "availability" => %w[ availability transparency ], "recurrence" => %w[ recurrence recurrenceData recurringEventId ],
    "meeting" => %w[ conferenceData hangoutLink googleMeetUrl ], "color" => %w[ colorId ], "reminders" => %w[ reminders overrideReminders ] }.freeze
  # A line that says it is Brain's, which the agent counts, whole or not.
  MARKED = /^brain:/
  MARK = %r{^brain:([A-Z]+-\d{4,}) \d{8}T\d{6}Z/\d{8}T\d{6}Z [0-9a-f]{8}$}
  EVENT_ID = /\A[A-Za-z0-9_@.-]{5,300}\z/
  # Of an event nobody approved here, what is longer than this is not kept.
  TITLE_MAX, TIME_MAX = 300, 40
  # More events than this are no answer Brain reads.
  EVENTS_MAX = 500

  class << self
    def sheet(payload) = Sheet.new(payload)
    def kind?(kind) = KINDS.key?(kind)

    def mark(code, title:, from:, to:)
      "brain:#{code} #{[ from, to ].map { it.getutc.strftime("%Y%m%dT%H%M%SZ") }.join("/")} #{title_digest(title.to_s.squish)}"
    end

    def mark_of(event) = event["description"][MARK]

    # The code an event's mark names, when the mark says the times and the title the event has: it is Brain's, and nobody changed it.
    def own?(title:, description:, from:, to:)
      found = description.to_s.match(MARK)
      found[1] if found && found[0] == mark(found[1], title:, from:, to:)
    end

    # What tells an event from any other, by its text and by all he can change in it. A payload's event has the seal it will have once written.
    def seal(event)
      Approval.digest([ event["title"].to_s.strip, *event.values_at("start", "end").map { moment(it) }, event["description"].to_s.gsub(/\r\n?/, "\n").strip, *touched(event) ])
    end

    # Of `MORE`, what is there and is not as Brain writes it.
    def touched(event) = MORE.filter_map { |name, as_written| [ name, event[name] ] if event.key?(name) && !as_written.(event[name]) }

    # Whether an event of a snapshot says that he touched something in it. What it does not say is no reason to think so: it was read for
    # what is busy.
    def touched_raw?(fields) = MORE.any? { |name, as_written| RAW.fetch(name, [ name ]).any? { fields.key?(it) && !as_written.(fields[it]) } }

    # Whether Brain can hand this over: something to do, each event whole, with its own mark, and one to take out with its id. A mark
    # goes in and comes out at once only when the one that comes out is a copy of the one that stays. All of it is within the days
    # looked at and counted, or the look would not find it and it would be written twice. But for those `by_id`, which a round only looks for: a look
    # asks for each by its id, wherever it is.
    def shaped?(payload, by_id: [])
      create, delete = payload.values_at("create", "delete")
      return false unless [ create, delete ].all?(Array) && (create + delete).any? && %w[ calendar timeZone visibility from to ].all? { payload[it].is_a?(String) && payload[it].present? }
      return false unless (create + delete).all? { marked?(it) } && delete.all? { it.key?("id") }
      return false unless create.all? { !it.key?("unsure") || (it["unsure"] == true && !it.key?("id")) }
      # What else one had would leave with it, and he would not have read it.
      return false unless create.all? { (it.keys - FIELDS - %w[ id unsure ]).empty? } && delete.all? { (it.keys - FIELDS - %w[ id ]).empty? }

      ids, days = ids(payload), Time.iso8601(payload["from"])..Time.iso8601(payload["to"])
      new, marks = create.reject { it.key?("id") }.map { mark_of(it) }, create.map { mark_of(it) }

      ids.uniq == ids && ids.all? { it.to_s.match?(EVENT_ID) } && marks.uniq == marks && (new & delete.map { mark_of(it) }).empty? && (create + delete.reject { it["id"].in?(by_id) }).all? { days.cover?(Time.iso8601(it["start"])) }
    rescue ArgumentError
      false
    end

    # The events of it Brain knows by id: a look says of each whether it is there.
    def ids(payload) = payload.values_at("create", "delete").flatten.filter_map { it["id"] if it.key?("id") }

    # The tools of the door's list this turn needs, and no other: one that only creates is not given the one that deletes.
    def tools(listed, payload, kind: KIND)
      needed = kind == KIND ? [ *(CREATES if payload["create"].any?), *(DELETES if payload["delete"].any?) ] : KINDS.fetch(kind)
      listed.select { it.to_s.split("__").last.in?(needed) }
    end

    # What the agent is handed: to look, the days and the events to find; to act, the payload; to take out alone, those events.
    def handed(payload, kind: KIND)
      case kind
      when LOOK then payload.slice("calendar", "timeZone", "from", "to").merge("ids" => ids(payload))
      when REMOVAL then payload.slice("calendar", "timeZone", "delete")
      else payload.except("agent").merge("create" => payload["create"].map { it.except("id", "unsure") })
      end
    end

    # The payload with the id each event to be there was last read under, by the reports of the turns before this one: the look asks for
    # it by that, and finds it with its mark taken away, or on another day.
    def located(payload, reports)
      read = reports.each_with_object({}) do |report, found|
        report["gone"].to_a.each { found.delete(it) }
        report["events"].to_a.each { |event| found[event["id"]] = found.fetch(event["id"], {}).slice("mark").merge(event) }
      end.except(*payload["delete"].pluck("id"))

      payload.merge("create" => payload["create"].map { |event|
        id, = read.select { |_, found| found["mark"] == mark_of(event) }.min_by { |id, found| [ found["seal"] == seal(event) ? 0 : 1, id == event["id"] ? 0 : 1 ] }
        id ? event.except("unsure").merge("id" => id) : event
      })
    end

    # What is left to do after a look: the events that are not there, and those to take out that are as Brain wrote them. One he
    # changed is his: it is not written again, nor taken out. A second copy comes out only while the first is there as Brain wrote it:
    # else it is the block that stays.
    def rest(payload, look)
      delete = as_left(payload, look)
      delete -= payload["create"].filter_map { |event| delete.find { mark_of(it) == mark_of(event) } if whole(event, delete, look).empty? }
      payload.merge("create" => payload["create"].reject { staying(it, delete, look).any? }, "delete" => delete)
    end

    # How many of them he changed there, by that look.
    def changed(payload, look)
      delete, left = rest(payload, look)["delete"], (payload["delete"] - as_left(payload, look)).pluck("id")
      look.report["events"].count { it["id"].in?(left) } + payload["create"].count { staying(it, delete, look).any? && whole(it, delete, look).empty? }
    end

    # How much of it is done, by a look: `{ there:, gone: }`.
    def done(payload, look)
      { there: payload["create"].size - rest(payload, look)["create"].size, gone: (payload["delete"].pluck("id") - look.report["events"].pluck("id")).size }
    end

    def nothing?(payload) = payload.values_at("create", "delete").all?(&:empty?)

    # The first events of what is left that go in one turn, as many as the block takes: those that go in before those that come out.
    def turn(rest)
      %w[ create delete ].flat_map { |list| rest[list].map { [ list, it ] } }.inject(rest.merge("create" => [], "delete" => [])) do |part, (list, event)|
        wider = part.merge(list => part[list] + [ event ])
        yield(wider) ? wider : (return part)
      end
    end

    # What is left after that turn.
    def without(rest, turn) = rest.merge(%w[ create delete ].index_with { rest[it] - turn[it] })

    # The attempt's fields for an answer, `document` being nil when it cannot be read. `known` says which of some ids an earlier turn of
    # the door read already: none of them is a new event. A `wary` look, with nobody there to read what it found, does not believe that all is
    # gone when it sees no event the door knows, of those it asked for or any other: that is what the calendar of another account looks like.
    def judge(document, payload, kind: KIND, wary: false, known: ->(_ids) { [] })
      look = kind == LOOK
      events, gone, marked = events_in(document&.dig("events"), payload), document && ids_in(document["gone"]), document&.dig("marked")
      return failed(look ? :look_unreadable : :unreadable) unless events && gone && (kind == REMOVAL || marked.is_a?(Integer)) && (!look || document["status"] == "ok")

      report = { "status" => document["status"], "marked" => (marked unless kind == REMOVAL), "events" => events, "gone" => gone - events.pluck("id"), "to" => (payload["to"] if look) }.compact
      return acted(payload, report, known) unless look

      judged = looked(payload, report, document["events"].count { it["description"].to_s.match?(MARKED) })
      wary && judged[:status] == "ok" && known.(events.pluck("id")).empty? ? failed(:nowhere, count: ids(payload).size, read_back: { "nowhere" => true }) : judged
    end

    def failed(reason, report: {}, read_back: {}, **values)
      { status: "falhou", message: I18n.t(reason, scope: "doors.calendar.failures", **values), report:, read_back: }
    end

    private
      # A day alone, or what is no time, is itself: an event that has one is not as Brain wrote it.
      def moment(value)
        Time.iso8601(value).utc.iso8601
      rescue ArgumentError
        value
      end

      # What the look found of an event that is to be there, but for what is to come out: a copy of it is not it.
      def staying(event, delete, look)
        look.report["events"].select { |found| (found["id"] == event["id"] || found["mark"] == mark_of(event) || found["seal"] == seal(event)) && delete.none? { it["id"] == found["id"] } }
      end

      def marked?(event)
        event.is_a?(Hash) && FIELDS.all? { event[it].is_a?(String) && event[it].present? } && own?(title: event["title"], description: event["description"], from: Time.iso8601(event["start"]), to: Time.iso8601(event["end"])).present?
      rescue ArgumentError
        false
      end

      # Of those, the ones as Brain wrote it.
      def whole(event, delete, look) = staying(event, delete, look).select { it["seal"] == seal(event) }

      # The events to take out that are as Brain wrote them.
      def as_left(payload, look) = payload["delete"].select { |event| look.report["events"].any? { it["id"] == event["id"] && it["seal"] == seal(event) } }

      # Nothing is known of an event the agent said only a part of, nor of one it was asked for and left out, nor when it counted more
      # than the ones it `listed`.
      def looked(payload, report, listed)
        unsaid = [ report["events"].count { it["seal"].nil? } + (ids(payload) - report["events"].pluck("id") - report["gone"]).size, report["marked"] - listed ].max
        unsaid.positive? ? failed(:unsaid, count: unsaid) : { status: "ok", message: nil, report: report.merge("gone" => report["gone"] & ids(payload)), read_back: {} }
      end

      def acted(payload, report, known)
        return failed(:unreadable) if report["events"].any? { it["seal"].nil? }

        seals, found = report["events"].pluck("seal"), report["events"].to_h { [ it["id"], it["seal"] ] }
        there = payload["create"].count { seal(it).in?(seals) }
        gone, still = payload["delete"].partition { it["id"].in?(report["gone"]) }
        kept = still.count { found.key?(it["id"]) && found[it["id"]] != seal(it) }
        odd = odd(payload, report, known)
        beyond = odd.values.flatten
        report = report.merge("written" => report["events"].filter_map { it["id"] if it["seal"].in?(payload["create"].map { |event| seal(event) }) } - beyond)
        read_back = { "create" => payload["create"].size, "there" => there, "delete" => payload["delete"].size, "gone" => gone.size, "kept" => kept, "beyond" => beyond.presence }.compact

        if beyond.any?
          message = odd.map { |reason, ids| I18n.t(reason, scope: "doors.calendar.failures", count: ids.size, ids: ids.first(5).join(", ")) }.join(" ")
          { status: "falhou", message:, report:, read_back: }
        elsif there == payload["create"].size && still.size == kept
          { status: "ok", message: nil, report:, read_back: }
        else
          failed(:halfway, report:, read_back:, there:, create: payload["create"].size, gone: gone.size, delete: payload["delete"].size)
        end
      end

      # The ids of what the agent says it did and nobody asked it to (`beyond`: an event taken out, one written, one written twice), and of
      # what it says is new and was read before (`again`).
      def odd(payload, report, known)
        asked, marks = payload["delete"].pluck("id"), payload["create"].map { mark_of(it) }
        written = report["events"].reject { it["id"].in?(asked) }
        again = known.(written.pluck("id"))

        { beyond: (report["gone"] - asked) | written.reject { it["id"].in?(again) || marks.delete(it["mark"]) }.pluck("id"), again: }.compact_blank
      end

      # Each event as the agent read it, or nil when one of them says no id, or two say the same. One with something left out has no seal.
      # One with a mark that the payload does not have says where it stands too: nothing else here could tell him which it is.
      def events_in(list, payload)
        return unless list.is_a?(Array) && list.size <= EVENTS_MAX

        approved = payload.values_at("create", "delete").flatten.map { seal(it) }

        list.map do |event|
          return unless event.is_a?(Hash) && event["id"].to_s.match?(EVENT_ID)

          whole = [ *FIELDS, *MORE.keys ].all? { event.key?(it) } && event.values_at("start", "end").all? { it.is_a?(String) && it.present? }
          read = { "id" => event["id"], "mark" => event["description"].to_s[MARK], "seal" => (seal(event) if whole) }.compact
          read["mark"] && read["seal"] && !read["seal"].in?(approved) ? read.merge(where(event, read["mark"])) : read
        end.uniq.then { it if it.pluck("id").uniq.size == it.size }
      end

      # Its times, and its title while it is the one the mark names: another one is his own words, which are not kept.
      def where(event, mark)
        title = event["title"].to_s.squish
        { "title" => (title if mark.end_with?(" #{title_digest(title)}") && title.length <= TITLE_MAX), **event.slice("start", "end").select { |_, at| at.length <= TIME_MAX } }.compact
      end

      def title_digest(title) = Digest::SHA256.hexdigest(title).first(8)

      def ids_in(list) = Array(list).grep(String).grep(EVENT_ID).first(EVENTS_MAX)
  end
end
