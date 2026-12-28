# What a round of Auto-sync does on his Drive under his standing yes (J-05, Doors::Folder::StandingYes): the folders of the opportunities that
# have none, one after the other, each a send of its own (Doors::Folder::Sending) with its run, its looks and its one write. It does less
# than he may, one by one:
#
# - only for an opportunity the door never asked a folder for nor saw one of, in any root: one he deleted, moved or renamed is not made again;
# - nothing that a yes of his would have to be told first (`unsure`, Doors::Folder::WARNINGS) goes by itself;
# - while nobody knows what became of one, no other is asked for: he is asked, in Revisão, once for each;
# - what is missing, the yes, and whether he canceled are looked at again before each one.
#
# At most StandingYes::PER_ROUND, those whose last send is the oldest first, so that one that never ends well does not hold the rest.
class Doors::Folder::Round
  class << self
    def words(key, **) = I18n.t(key, scope: "doors.folder.round", **)

    # Of these records (`{ code:, title: }`), those a round would make a folder for now, as payloads, in the order it would.
    def missing(setting, listed)
      known, last = known_of(setting), Doors::Folder::Sending.last_ids(setting.door)

      listed.filter_map { |record| yield(record) unless known[record[:code]]&.touched? }.reject { it.keys.intersect?(TOLD_FIRST) }
        .sort_by { [ last.fetch(it["code"], 0), it["code"] ] }
    end

    # Of these records, the codes of those nobody knows the end of, in the root of now.
    def unsure(setting, listed) = Doors::Folder::Standing.all(setting.door, setting.root).select { |_, known| known.unsure? }.keys & listed.pluck(:code)

    private
      # What the door had to do with each record, wherever its root was.
      def known_of(setting) = Doors::Folder::Standing.all(setting.door, nil)
  end

  # What a payload says when he has to read something before his yes, or when there was a folder. That one is in a root of before (`elsewhere`)
  # is known already by the door having had to do with it (`touched?`): it stays, so that whatever a yes of his is told first is in one list.
  TOLD_FIRST = [ "folder", "unsure", *Doors::Folder::WARNINGS ].freeze

  # `listed` answers the records that may have a folder now, and `making` the payload of one; `command` is the one whose plan says, before each
  # write, whether that folder still stands (Doors::Folder::Sending).
  def initialize(round, setting, command:, listed:, making:)
    raise ArgumentError, "only a round of Auto-sync makes folders by itself" unless round&.kind == AutoSync::KIND

    @round, @setting, @command, @listed, @making = round, setting, command, listed, making
    @made, @found, @tried = 0, 0, []
  end

  # The step's words, or why there was nothing for it to do (Run::Skipped).
  def make
    Autonomy::Policy.authorize_standing(@setting, Doors::Folder::StandingYes::ACTION)
    record_made
    Doors::Folder::StandingYes.record_ends
    @yes = Doors::Folder::StandingYes.of(@setting)
    skip(@yes.given? ? :ended : :not_given) unless @yes.in_force?
    ask_about_unknown
    skip :held if unknown?
    refuse_unready
    skip :none if missing.empty?
    skip :hidden if hidden?

    while @tried.size < Doors::Folder::StandingYes::PER_ROUND && go_on? && (payload = missing.first)
      send_one payload
    end
    told
  end

  private
    # What would keep any of them from leaving, said once.
    def refuse_unready
      busy = Doors::Folder::Sending.busy
      raise Run::Skipped, busy if busy

      Doors::AgentRun.refuse_unready(@setting, Doors::Folder::KIND)
    rescue Brain::Error => refused
      raise Run::Skipped, refused.message
    end

    def send_one(payload)
      @tried << payload["code"]
      run = start(payload)
      run.execute_now
      run.reload

      known = Doors::Folder::Standing.of(@setting.door, *payload.values_at("root", "code"))
      if known.mine?
        @made += 1
        record_made
      elsif known.there? then @found += 1
      elsif known.unsure?
        ask_about_unknown
        raise Run::Ask, said(:unknown, code: payload["code"])
      # He has more than one, or moved it meanwhile: that is an answer, and the page says it.
      elsif known.touched? then nil
      elsif hidden? then skip :hidden
      elsif go_on? && !run.canceled? then raise(Run::Failure, said(:stopped, code: payload["code"], why: run.steps.first.message))
      end
      # A send he canceled ends its step, as any run's, and the round with it.
      raise Run::Warning, said(:interrupted) if run.canceled?
    end

    # Each folder a round made has its line in Atividade, once: a round that was cut between the look and the line leaves it to the next.
    def record_made
      told = @setting.events.where(action: "door_setting_folder_made").map { [ it.particulars["code"], it.source ] }
      made = Doors::Folder::Standing.all(@setting.door, nil).flat_map { |code, known| known.made_in_rounds.map { |round| [ code, round ] } }
      (made - told).each { |code, round| @setting.record_folder_made(code, source: round) }
    end

    def start(payload)
      Run.start_inside(@round, Doors::Folder::Sending::RUN, prov: "sistema",
        arguments: { door: @setting.door, approval: @yes.approval.id, command: @command, params: { code: payload["code"] }, payload: })
    rescue Brain::Error::Validation
      # Another job came first, between the look at it and the start.
      raise Run::Warning, said(:interrupted)
    end

    # Nothing of his to put right: until P4-13i, Brain itself keeps his connector from a run with nobody present.
    def hidden? = Doors::AgentRun.hidden?(@setting)

    def missing = self.class.missing(@setting, @listed.call, &@making).reject { it["code"].in?(@tried) }.map { it.merge("round" => @round.code) }

    # Asked past the query cache, which another process never clears. A send of his that came meanwhile goes first: the start says so (`start`).
    def go_on? = ApplicationRecord.uncached { !Run.exists?(id: @round.id, status: Run::STATUSES[:canceled]) && Doors::Folder::StandingYes.of(@setting).then { it.in_force? && it.approval == @yes.approval } }

    def unknown? = self.class.unsure(@setting, @listed.call).any?

    # Each folder a round asked for that nobody knows the end of is a question of his, once, whatever he answered since. A round that was cut
    # asked nothing, and the next one does.
    def ask_about_unknown
      self.class.unsure(@setting, @listed.call).each do |code|
        send = Doors::Folder::Sending.runs(@setting.door, code, root: @setting.root).order(:id).last
        next unless send.arguments["payload"].key?("round")

        text = self.class.words(:question, code:, at: send.created_at.in_time_zone(Current.zone).strftime("%d/%m/%Y %H:%M"))
        next if Question.exists?(dedupe_key: Question.dedupe_key_for(text, [ code ]))

        Question.ask(text:, options: [ self.class.words(:understood) ], context: [ code ], kind: "confirmacao", run: nil, prov: "sistema", source: @round.code)
      end
    end

    def told
      return said if missing.empty? || go_on?

      raise Run::Warning, said(:interrupted)
    end

    # How far it got, in words, with how it ended when that was not well.
    def said(key = nil, **)
      left = missing.size
      [ (words(:made, count: @made) if @made.positive?), (words(:found, count: @found) if @found.positive?), (words(:none_made) if (@made + @found).zero?), (words(key, **) if key),
        (words(:left, count: left) if left.positive?) ].compact.join(" ")
    end

    def skip(reason) = raise(Run::Skipped, words(reason))
    def words(...) = self.class.words(...)
end
