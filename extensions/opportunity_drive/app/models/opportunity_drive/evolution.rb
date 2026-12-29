module OpportunityDrive
  # "Evolução da solução" (spec/06 §7; Brain 2's `onepager.evolution`): how the opportunity was mapped and what the analysis made of it, from its history alone and in the
  # order it was recorded: its titles, its stages with their reasons, what it became in the plan, and the notes the owner left in Brain 2. Nothing here is written by an
  # agent for the document, and a history with none of it is an empty text, which the Resumo says as it does of any other.
  class Evolution
    PREFIX = "opportunity_"
    PROMOTED, DROPPED = "em-andamento", "descartada"
    FIRST = "ideia"
    # A reason and a note are told in short, each on one line, and only so many moves fit in a row: he has the others in Brain.
    REASON_MAX, NOTE_MAX, LINES_MAX = 180, 220, 12
    # "Dono (07/12): …", as he signed them in Brain 2: the line says both already.
    SIGNED = /\A\s*dono\s*(\([^)]*\))?\s*:\s*/i

    # The nodes of the plan an event names.
    def self.nodes_in(event) = event.action == "opportunity_promoted" ? event.particulars.values_at("node", "project", "goal").compact : []

    def initialize(opportunity, around, written_at: nil)
      @opportunity, @around = opportunity, around
      @written_on = written_at&.in_time_zone(Brain::Extensions.now.time_zone)&.to_date
    end

    def text = [ solved, *shortened(lines) ].compact.join("\n")

    private
      # `was` is the title before a rename.
      Line = Data.define(:kind, :on, :text, :was)

      def events = @events ||= @around.history(@opportunity["code"])
      def promotion = events.reverse.find { it.action == "opportunity_promoted" }

      def lines
        @title, @stage = nil, FIRST
        events.each_with_object([]) do |event, told|
          line = case event.action.delete_prefix(PREFIX)
          when "added" then added(event)
          when "renamed" then renamed(event, told)
          when "status_changed" then moved(event)
          when "promoted" then promoted(event)
          when "revised" then note(event)
          end
          told << line if line
        end
      end

      def added(event)
        @title, @stage = event.particulars["after"].to_h.values_at("title", "status").then { |title, stage| [ title, stage || FIRST ] }
        return if @title.blank?

        reason = short(event.particulars["reason"], REASON_MAX)
        key = @stage == FIRST ? "added" : (reason ? "added_in_why" : "added_in")
        line(event, key, title: quoted(@title), stage: stage(@stage).downcase, reason:)
      end

      # Of several in a row in one day the last one counts, and one that gave back the title of before that day is none.
      def renamed(event, told)
        same_day = told.pop if told.last&.kind == "renamed" && told.last.on == event.occurred_on
        was, @title = same_day ? same_day.was : @title, event.particulars["after"]
        line(event, "renamed", was:, title: quoted(@title)) unless @title == was
      end

      # One to where it is already is none: Brain 2 recorded a promotion and then its move, and the promotion says it.
      def moved(event)
        from, @stage = event.particulars["before"] || @stage, event.particulars["after"]
        return if from == @stage

        reason = short(event.particulars["reason"], REASON_MAX)
        line(event, reason ? "moved_why" : "moved", from: stage(from), to: stage(@stage).downcase, reason:)
      end

      def promoted(event)
        @stage = PROMOTED
        project, goal = event.particulars.values_at("project", "goal")
        node = event.particulars["node"]
        where = if node == goal || node.nil? then say("goal", goal: named(goal))
        elsif node == project then say("project", project: named(project))
        else say(project ? "deliverable_in" : "deliverable", deliverable: named(node), project: named(project))
        end
        line(event, "promoted", where:)
      end

      def note(event)
        text = short(event.particulars["note"].to_s.sub(SIGNED, ""), NOTE_MAX)
        line(event, "note", text:) if text
      end

      # What takes care of it now, said first; and that the Detalhamento was written before that, when it was. Nothing does, of one that was dropped.
      def solved
        project, deliverable = @opportunity.values_at("project_code", "deliverable_code")
        return if @opportunity["status"] == DROPPED || !(project || deliverable)

        where = if deliverable then say(project ? "deliverable_in" : "deliverable", deliverable: named(deliverable), project: named(project))
        else say("project", project: named(project))
        end
        on = promotion&.occurred_on
        [ on ? say("since", day: day(on), where:) : say("solved", where:), (say("earlier", day: day(@written_on)) if on && @written_on && @written_on < on) ].compact.join(" ")
      end

      # The first one stays, and the last ones.
      def shortened(lines)
        texts = lines.map(&:text)
        return texts if texts.size <= LINES_MAX

        [ texts.first, say("skipped", count: texts.size - LINES_MAX), *texts.last(LINES_MAX - 1) ]
      end

      def line(event, kind, was: nil, **values) = Line.new(kind:, was:, on: event.occurred_on, text: say(kind, day: day(event.occurred_on), **values))
      def say(key, **values) = I18n.t(key, scope: "opportunity_drive.one_pager.evolution", **values)
      def day(date) = date.strftime("%d/%m/%Y")
      def stage(status) = I18n.t(status, scope: "opportunities.stages", default: status.to_s.squish)
      def named(code) = @around.node(code) || code.to_s.squish

      # Inside Brain's quotation marks: one of the title's own does not end them.
      def quoted(title) = title.to_s.squish.tr("“”", "‘’")

      def short(text, max) = text.to_s.squish.truncate(max, separator: " ", omission: "…").presence
  end
end
