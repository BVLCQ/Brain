# The one thing Brain does to his calendar with nobody present (P-11, ADR-0003 Amendment): a round of Auto-sync takes out what the
# door's declared action lists (Foco's `remove_closed`: the blocks still ahead of tasks that closed). It has no yes of his, so it does
# less than a send (Doors::Calendar::Sending) and asks more:
#
# - it only takes out, and only what a send of this Brain recorded as it wrote it and a look, just before, read back as it was written;
# - what it may take is asked of the extension again before each turn that deletes, so a task reopened meanwhile keeps its block;
# - an event that would begin while the agent may still be at work stays (`SPARE`);
# - it works beside no send, restore, import or update, and with the door shut or the action turned off no agent is asked for anything.
#
# The turn that deletes is not believed about itself: its agent may answer before the calendar does, or say it took out what it did not. So
# another look follows, always, and only what a look says is recorded. It counts too: a number that is not the one that should be is a
# warning, as a send's is, and here nobody was watching.
#
# What it asks for is kept in the round before the agent starts (Run#record_asked_out). So a round that was cut is known by the next one
# to have asked, and what the looks since found says what became of it (`asked_out`). The next round looks for each one whose end nobody
# knows, also when it may not come out any more (its task reopened, its hour come): that list is the asks', not the extension's.
class Doors::Calendar::Removal
  # The longest an agent works: what begins before that may have begun by the time it is deleted.
  SPARE = Harness::Restriction::TIMEOUT
  # How far back a round is looked at.
  SINCE = 30.days

  # An event the rounds asked an agent to take out. `state` is what the first look since says: `taken` when it is gone and the run that
  # deletes had said so, `gone` when it is gone and none had (the run was cut, or said it stayed), `there` when it stayed, and `unknown`
  # while no look said anything of it. A calendar may be slow to forget an event: when the run had said it is gone and the look still finds it
  # as Brain wrote it, that is `doubted`, and the second look settles it: `gone`, since he may have deleted it himself after that warning, or `there`.
  Asked = Data.define(:event, :state) do
    def out? = state.in?(%w[ taken gone ])
    def open? = state.in?(%w[ unknown doubted ])
  end

  class << self
    def words(key, **) = I18n.t(key, scope: "doors.calendar.removal", **)

    # Whether a round is at it now: its step works, and holds the calendar's lock.
    def at_work?
      Original::MoveLock.held?(Doors::Calendar::Sending::LOCK) && Run.at_work(AutoSync::KIND)&.steps.to_a.any? { it.key == "focus" && it.running? }
    end

    # Each event the rounds asked for, by what the looks of the door found after that; the last ask of one speaks for it.
    def asked_out(door)
      asked = Run.where(kind: AutoSync::KIND, created_at: SINCE.ago..).order(:id).flat_map(&:asked_out).select { it["door"] == door }
      became(asked, door).group_by { it.event["id"] }.values.map { |asks| asks.find(&:out?) || asks.last }
    end

    # What the looks of the door found since of each of these asks (Run#asked_out), in their order; with `by`, those until then.
    def became(asked, door, by: nil)
      return [] if asked.empty?

      attempts = Doors::Attempt.where(door:, id: asked.pluck("after").min.succ.., created_at: ..by).order(:id).to_a
      asked.map { |ask| Asked.new(event: ask["event"], state: state_of(ask, attempts)) }
    end

    # Of what the rounds asked for, the events whose end is still open and that one could look for now: the door open, and the agent it has
    # one that has read them.
    def within_reach(setting)
      Doors::AgentRun.refuse_unready(setting, Doors::Calendar::KIND)
      return [] if Doors::AgentRun.hidden?(setting)

      Doors::Attempt.read_there(setting.door, asked_out(setting.door).select(&:open?).map { it.event["id"] }, by: Doors::AgentRun.agent)
    rescue Brain::Error
      []
    end

    # Whether the last look that said how the calendar is found in it none of the events Brain knows, and was not believed.
    def lost?(door)
      looks = Doors::Attempt.where(door:, kind: Doors::Calendar::LOOK)
      looks.where(status: "ok").or(looks.where("json_extract(read_back, '$.nowhere')")).order(:id).last&.read_back.to_h.key?("nowhere")
    end

    private
      def state_of(ask, attempts)
        id, since = ask["event"]["id"], attempts.select { it.id > ask["after"] }
        first, second = since.select { |attempt| attempt.kind == Doors::Calendar::LOOK && (gone?(attempt, id) || found(attempt, id)) }
        said = first && since.any? { it.id < first.id && it.kind == Doors::Calendar::REMOVAL && gone?(it, id) }

        if first.nil? then "unknown"
        elsif gone?(first, id) then said ? "taken" : "gone"
        elsif !said || found(first, id)["seal"] != Doors::Calendar.seal(ask["event"]) then "there"
        elsif second.nil? then "doubted"
        else gone?(second, id) ? "gone" : "there"
        end
      end

      def gone?(attempt, id) = id.in?(attempt.report["gone"].to_a)
      def found(attempt, id) = attempt.report["events"].to_a.find { it["id"] == id }
  end

  # `listed` answers the payload of what may come out now, which may be nothing, over the days a look covers; `told` is called after each run that could have said what
  # became of an event asked for.
  def initialize(round, setting, action, listed:, told:)
    raise ArgumentError, "only a round of Auto-sync takes events out by itself" unless round&.kind == AutoSync::KIND

    @round, @setting, @action, @listed, @told = round, setting, action, listed, told
    @kept = @left = @away = @unseen = 0
    @asked = []
  end

  # The step's words, or why there was nothing for it to do (Run::Skipped).
  def take_out
    @told.call
    skip :turned_off unless allowed?
    @payload = to_look_for || skip(:none)
    raise Run::Skipped, Doors::Calendar::Sending.words(:left_working) if left_working?
    Doors::Calendar::Sending.refuse_unready(@setting, @payload)

    Doors::Apart.hold(Doors::Calendar::Sending::LOCK) do |lock|
      @lock = lock
      skip :busy if beside?
      # Asked again now that nobody else can be at it: another round may have ended meanwhile.
      @payload = known_to(@agent = Doors::AgentRun.agent, to_look_for || skip(:none))
      skip :hidden if hidden?
      take_what_stands(look)
    end
  rescue Doors::Apart::Held, Original::MoveLock::Restoring
    skip :busy
  rescue Brain::Error => refused
    # Once an agent was sent to delete, nobody may say that nothing was started.
    raise Run::Failure, words(:unknown, count: @asked.size) if @asked.any?
    raise @began ? Run::Failure : Run::Skipped, refused.message
  end

  private
    def allowed? = AutoSync::Settings.current.remove_closed?

    # A send he approved goes first, whether it is at work or waits in the queue.
    def beside? = Run.at_work(Doors::Calendar::Sending::RUN).present? || Doors::Apart.trouble.present?

    # An agent that outlived the Brain that started it holds the lock, with no job of ours beside it.
    def left_working? = Original::MoveLock.held?(Doors::Calendar::Sending::LOCK) && !beside?

    # What may come out now, and every event a round asked for whose end nobody knows, or nil for neither. Of those, the ones that are not listed any
    # more are only looked for, each by its id (`by_id`), whatever its day: the days whose events the agent lists stay the extension's, and
    # `still` keeps them from the turn that deletes.
    def to_look_for
      listed, @open = in_time(@listed.call), self.class.asked_out(@setting.door).select(&:open?).map(&:event)
      others = @open.reject { it["id"].in?(listed["delete"].pluck("id")) }
      @by_id = others.pluck("id")
      listed.merge("delete" => listed["delete"] + others).then { it if it["delete"].any? }
    end

    def open?(event) = @open.any? { it["id"] == event["id"] }

    # Of these events, the ones this agent has read in the calendar. Another agent has a connector of its own, maybe on another account, and
    # what it does not find there says nothing of the one Brain wrote in.
    def known_to(agent, payload)
      read = Doors::Attempt.read_there(@setting.door, payload["delete"].pluck("id"), by: agent)
      known, away = payload["delete"].partition { it["id"].in?(read) }
      @unseen, @away = away.partition { open?(it) }.map(&:size)
      known.any? ? payload.merge("delete" => known) : raise(Run::Skipped, away_words)
    end

    # Wary while there is an event whose end is not open: nothing of Brain's took that one out.
    def look
      run(look: true, wary: @payload["delete"].any? { !open?(it) }).tap do |seen|
        @told.call
        skip :hidden if !seen.ok? && hidden?
        raise seen.read_back["nowhere"] ? Run::Warning : Run::Failure, seen.message unless seen.ok?
      end
    end

    # Nothing of his to put right: until P4-13i, Brain itself keeps his connector from a run with nobody present.
    def hidden? = Doors::AgentRun.hidden?(@setting)

    # Turn by turn, as a send does, each one of what is still listed when it starts, until one does not go well.
    def take_what_stands(seen)
      rest, @kept = Doors::Calendar.rest(@payload, seen), Doors::Calendar.changed(@payload, seen)
      turns = []

      until turns.any? { !it.ok? } || Doors::Calendar.nothing?(rest = still(rest))
        turn = Doors::Calendar.turn(rest) { Doors::AgentRun.fits?(it, kind: Doors::Calendar::REMOVAL) }
        rest = Doors::Calendar.without(rest, turn)
        @round.record_asked_out(turn["delete"], door: @setting.door, after: Doors::Attempt.maximum(:id).to_i)
        @asked += turn["delete"]
        turns << run(rest: turn, more: !Doors::Calendar.nothing?(rest))
      end
      @asked.any? ? settle(turns, left: rest["delete"], counted: seen.report["marked"]) : told(0)
    end

    # What became of what was asked for, by another look, whatever the agent said of it. When that one says nothing, nobody knows until a round
    # looks again. An agent that did what nobody asked is no matter of a look: the owner is told which event it was.
    def settle(turns, left:, counted:)
      seen = run(look: true)
      @told.call
      raise Run::Failure, turns.last.message if turns.last.read_back["beyond"]
      raise Run::Failure, words(:unknown, count: @asked.size) unless seen.ok?

      out = @asked.pluck("id") - seen.report["events"].pluck("id")
      stayed = Doors::Calendar.rest(@payload.merge("delete" => @asked), seen)["delete"]
      @kept += @asked.size - out.size - stayed.size
      raise Run::Failure, words(:stopped) if !turns.last.ok? && (stayed + left).any?

      told out.size, untrue: (stayed.pluck("id") & turns.flat_map { it.report["gone"].to_a }).size, expected: counted - out.size, counted: seen.report["marked"]
    end

    # Of what is left, what the extension still lists and cannot begin meanwhile. With another job beside it, the action turned off, the round
    # cancelled or another agent at the door, nothing.
    def still(rest)
      ids = allowed? && !beside? && !cancelled? && Doors::AgentRun.agent == @agent ? in_time(@listed.call)["delete"].pluck("id") : []
      stays = rest["delete"].reject { it["id"].in?(ids) }
      @left += stays.size
      Doors::Calendar.without(rest, { "create" => [], "delete" => stays })
    end

    # Asked past the query cache, which another process's cancel never clears.
    def cancelled? = Run.uncached { Run.exists?(id: @round.id, status: Run::STATUSES[:canceled]) }

    # The payload with only the events that cannot begin while the agent works.
    def in_time(payload) = payload.merge("delete" => payload["delete"].select { Time.iso8601(it["start"]) > Current.time + SPARE })

    def run(**)
      @began = true
      Doors::AgentRun.unattended(@setting.door, action: @action, payload: @payload, by_id: @by_id, lock: @lock.to_io, **)
    end

    # How it ended, in words. What he should look at himself is a warning: an event the agent said it took out and is there, or a count that is
    # not the one that should be.
    def told(taken, untrue: 0, expected: nil, counted: nil)
      doubts = [ (words(:untrue, count: untrue) if untrue.positive?), (words(:miscounted, counted:, expected:) if counted != expected) ].compact
      said = [ words(taken.zero? ? :none_taken : :taken, count: taken), (words(:kept, count: @kept) if @kept.positive?), (words(:left, count: @left) if @left.positive?),
        away_words.presence, *doubts ].compact.join(" ")

      doubts.any? ? raise(Run::Warning, said) : said
    end

    def away_words = { away: @away, unseen: @unseen }.select { |_, count| count.positive? }.map { |key, count| words(key, count:, agent: @agent.name) }.join(" ")
    def skip(reason) = raise(Run::Skipped, words(reason))
    def words(...) = self.class.words(...)
end
