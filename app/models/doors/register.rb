# What left by one door (spec/06 §2, H-06), as Portas draws it under the door's facts: each run of the agent, the newest first, by its row in the
# egress register, which stands from before the agent starts, and what the agent answered (Doors::Attempt), when it did. It says what is
# recorded and nothing else: who asked, which agent, whose yes, how it ended. A page of it is a few queries, whatever the door ever sent.
class Doors::Register
  # The runs of a page; the ones before them are asked for by the last one's id.
  LIMIT = 20
  # How many of his sends are looked through, at most, for the record each run was about.
  SENDS = 200
  # An address in what the agent said, up to what may carry a key: with a scheme, or with a dot before its `?` or `#`.
  ADDRESS = %r{((?:[a-z][a-z0-9+.-]*://[^[:space:]?#]*|[^[:space:]?#]*\.[^[:space:]?#]+))[?#][^[:space:]]+}i

  # `code` is the record it was about, when one tells; `page` the address of the extension's page where it is undone, that record's `own` if it has one.
  # `ending` is how the act this was a turn of ended (Acts), `part` whether another line has it.
  Line = Data.define(:entry, :under_way, :code, :page, :own, :ending, :part) do
    delegate :kind, :harness, :approval, :presence, :created_at, :payload_digest, :attempt, to: :entry

    # How it ended. One with no answer is `under_way` only while an agent holds its payload: any other, nobody knows how it ended. A turn that wrote ends
    # as its act did, whatever its agent answered; a look changed nothing, whatever it found.
    def state
      if attempt.nil? && under_way then "under_way"
      elsif in_turns? && !look? then ending&.state || (part ? "part" : "unknown")
      elsif attempt.nil? then "unanswered"
      elsif look? then attempt.ok? ? "looked" : "unseen"
      else attempt.ok? ? "done" : "failed"
      end
    end

    def look? = Doors::Register.look?(kind)
    def in_turns? = Doors::Attempt.in_turns(kind).present?

    # Whose yes it went under: his, given here or relayed by an agent; the one that stays (J-05); none, for what the door declares it does by
    # itself (P-11) or what he asked for at one press (J-08); or `unknown`.
    def yes
      if approval then approval.command.in?(Approval::STANDING) ? "standing" : (approval.presence == "owner" ? "own" : "relayed")
      elsif presence == "unattended" then "declared"
      elsif presence.in?(%w[ owner agent ]) && kind.in?(Doors::Attempt::FREE) then "asked"
      else "unknown"
      end
    end

    def asked_by = (attempt.actor_name.presence if attempt && presence == "agent")
    def refused_tools = attempt ? attempt.denials.size : 0
    # The agent's own words about a failure: data, never Brain's. An address in them stays without what may carry a key.
    def agent_said = (attempt.report["message"].presence&.gsub(ADDRESS, '\1…') if attempt&.falhou?)
  end

  # Whether a turn of this kind only looks.
  def self.look?(kind) = Doors::Attempt.in_turns(kind)&.then { kind == it::LOOK } || false

  # The doors anything ever left by.
  def self.doors = EgressEntry.where.not(door: nil).distinct.order(:door).pluck(:door)

  attr_reader :door

  # `before` comes from the address: anything but the id of a row is the first page.
  def initialize(door, before: nil)
    @door, @before = door, before.to_s[/\A[1-9]\d{0,17}\z/]&.to_i
  end

  def first? = @before.nil?
  def lines = @lines ||= entries.map { |entry| line(entry) }
  # What the page of the older ones is asked with, or nil when there is none.
  def older = (entries.last.id if rows.size > LIMIT)

  private
    def rows
      @rows ||= EgressEntry.where(door:).then { @before ? it.where(id: ...@before) : it }
        .includes(:harness, :approval, :attempt).order(id: :desc).limit(LIMIT + 1).to_a
    end

    def entries = rows.first(LIMIT)

    def line(entry)
      code = codes[entry.id]
      own = page.nil? || code.in?(shown)
      Line.new(entry:, code:, own:, under_way: entry.id.in?(under_way), page: page && (own ? "#{page.path}/#{code}" : page.path), ending: acts.ending_of(entry), part: acts.part?(entry))
    end

    # A run holds its payload from before its row is written until its answer is (Doors::AgentRun), so of the ones with no answer only the last of a
    # payload that is held is still at work.
    def under_way
      @under_way ||= begin
        silent = entries.reject(&:attempt)
        last = silent.any? ? EgressEntry.where(door:, payload_digest: silent.map(&:payload_digest)).group(:payload_digest).maximum(:id) : {}
        silent.select { last[it.payload_digest] == it.id && Run::Lock.kind_held?(Doors::AgentRun.claim_on(door, it.payload_digest)) }.map(&:id)
      end
    end

    def page = @page ||= DoorSetting.page(door)
    # Those whose own page is there.
    def shown = @shown ||= page ? page.among(codes.values.compact.uniq) : []

    def acts = @acts ||= Acts.new(door, entries)

    # The record each run was about, by the send that started it.
    def codes = @codes ||= door == Export::Drive::DOOR ? codes_of_exports : entries.to_h { [ it.id, acts.send_of(it)&.arguments&.dig("payload", "code") ] }

    def codes_of_exports
      approvals = entries.filter_map(&:approval_id)
      sent = Run.where(kind: Export::Drive::RUN).where("json_extract(arguments, '$.approval') IN (?)", approvals).order(id: :desc).limit(SENDS).to_h { it.arguments.values_at("approval", "export") }
      codes = Export.where(id: sent.values).pluck(:id, :code).to_h
      entries.to_h { [ it.id, codes[sent[it.approval_id]] ] }
    end
end
