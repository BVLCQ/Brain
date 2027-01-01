# The monthly cost meter (P5-09, H-01, spec/05 §7; Brain 2's `memory cost`): what the memory cost this month, by
# operation, in US dollars, computed here from recorded usage and the provider's measured prices. Nothing in it is an
# input or the LLM's own figure: the usage comes from Brain's own record (Memory::Usage, P5-09b) — the decider's calls
# Brain makes itself, one row per call with the tokens the wire gave, and the memory server's record of its calls,
# folded in daily — and the price of each line is the snapshot its rows were recorded at (MemoryProvider::Price,
# Hindsight::Prices); the cost is tokens × price. The meter asks the server's trace only for the days after the newest
# folded one, so the month survives Brain being off and the server's short retention. The egress register stays the
# audit log of calls and is no longer read here.
#
# The month is the calendar month in the machine's zone (B-14). A state says how the reading went, and a state never
# shows a number in place of one it could not compute:
#
# - `off`: memory is none; nothing runs and nothing costs;
# - `local`: the server did not answer and nothing that runs can cost (every slot is on this machine, and the server was
#   created so): zero is a certainty, not a reading;
# - `measured`: the rows, their costs and their total, `complete` only when every row is priced, every call read and
#   the reading reaches the month's first day — the table answered alone still measures, and says so;
# - `unavailable`: nothing could be read and something can cost;
# - `unsupported`: the provider on does not record its usage;
# - `elsewhere`: the memory is in a server that is not Brain's (P5-14), whose calls are paid by who runs it. Only what the table has of
#   this month is told: what this computer's server spent before, and the decider, which Brain itself asks.
#
# A reading that does not reach the month's first day says so through `covered_since`, and is not complete before
# that day. A live window the server's retention cuts through — the fold is behind, or has never run — is read
# from the cut on only, and the day it falls on is where the reading says it begins. The server is asked whenever
# memory runs, so a slot the owner turned cloud and back this month is still counted; the call is listed in the
# egress register, as every call is.
class Memory::CostMeter
  STATES = %w[ off local measured unavailable unsupported elsewhere ].freeze

  CURRENCY = "USD"

  # The rows in the order the card lists them: what the LLM wrote first, then the vectors, the reranker, the server's
  # own decisions and the decider Brain calls.
  KIND_ORDER = %w[ llm embedding rerank decision decider ].freeze

  MemoryProvider = Brain::Extensions::MemoryProvider

  attr_reader :month, :mode, :state, :rows, :retention_days, :complete

  def initialize(setup: MemorySetup.current, provider: Memory.provider, now: Current.time)
    @setup, @provider, @now = setup, provider, now
    @month = now.beginning_of_month
    @period = @month...@month.next_month
    @rows, @retention_days, @complete = [], nil, true
    @folded, @live_rows, @live_read = [], [], false
    @live_cut = false
    @mode = @setup.mode
    @state = read
  end

  # The month's cost in US dollars: the sum of the priced rows (one without a price adds nothing, and the note says
  # the total is partial). Zero is certain when nothing runs or nothing can cost; nil when nothing could be read.
  def total
    case state
    when "off", "local" then BigDecimal(0)
    when "measured" then rows.sum { it.cost || 0 }
    when "elsewhere" then rows.sum { it.cost || 0 } if rows.any?
    end
  end

  def calls
    rows.sum(&:requests)
  end

  # Whether the total is the whole month's cost: every call was read — the table's days and the trace of the days
  # after them (a trace that failed to read leaves the reading short) —, every row has a price, and the reading
  # reaches the first day of the month. Nothing that cannot cost needs estimating.
  def complete?
    if state == "measured"
      @complete && rows.all?(&:cost) && covered_since.nil?
    else
      %w[ off local ].include?(state)
    end
  end

  # The first day the reading still reaches, when it does not reach the month's first day: a day the live trace
  # begins on that sits after the newest folded one is a gap — a day lost between the fold and the trace —, a day
  # the server's retention cut through is read from the cut on only, and otherwise the reading starts where the
  # fold's proof and the table's oldest day begin.
  def covered_since
    reach = live_reach
    latest = Memory::Usage.newest_server_day
    if reach && reach > @month.to_date && (latest.nil? || reach > latest + 1 || @live_cut)
      reach
    else
      start = [ Memory::UsageFold.swept_since, Memory::Usage.oldest_server_day, reach ].compact.min
      start if start && start > @month.to_date
    end
  end

  # Whether the reading stopped at its cap, so the total covers the first calls only.
  def truncated?
    state == "measured" && !complete
  end

  def month_label
    I18n.t("memory.cost_meter.month", month: I18n.t("memory.cost_meter.months")[month.month], year: month.year)
  end

  def as_json(*)
    { "month" => month.strftime("%Y-%m"), "mode" => mode, "state" => state, "currency" => CURRENCY,
      "total" => total&.then { money(it) }, "complete" => complete?, "calls" => calls,
      "retention_days" => retention_days, "covered_since" => covered_since&.to_s,
      "rows" => rows.map { row_as_json(it) }, "note" => note }
  end

  # The one sentence that says what the reading is, in the owner's words.
  def note
    if state == "measured"
      measured_note
    else
      I18n.t("memory.cost_meter.states.#{state}")
    end
  end

  private
    def read
      return "off" if @mode == "none"
      return "elsewhere".tap { @rows = Memory::Usage.monthly_lines(@period) } if @setup.elsewhere?

      metering = provider_class
      return "unsupported" if metering.nil? || !metering.respond_to?(:usage)

      @folded = Memory::Usage.monthly_lines(@period)
      read_live(metering)

      if @live_read || @folded.any?
        # The table's lines and the trace's fold into one another where they name the same price snapshot: the
        # same leaf at two snapshots (the catalog moved between the fold and now) reads as two lines, each
        # priced at its own.
        @rows = (@folded + @live_rows).group_by(&:key).values.map { it.reduce(:merge) }
          .sort_by { |row| [ KIND_ORDER.index(row.kind) || KIND_ORDER.size, row.operation.to_s, row.model ] }
        "measured"
      else
        @setup.leaving.nothing? ? "local" : "unavailable"
      end
    end

    # The trace of the days the table does not hold yet. A server that does not answer, or one that answers outside
    # the contract, leaves the reading to the table: it measures what it holds and is not complete. The window is
    # read as cut when the server's retention line falls inside it (MemoryProvider::UsageLog#trimmed?): the
    # answer holds the calls from the line on only.
    def read_live(metering)
      log = metering.usage(period: live_period, setup: @setup.snapshot)
      raise MemoryProvider::Unavailable, "#{metering} answered a #{log.class} to usage" unless log.is_a?(MemoryProvider::UsageLog)

      @retention_days, @complete, @live_rows, @live_read = log.retention_days, log.complete, log.rows, true
      @live_cut = log.trimmed?(live_period, now: @now)
    rescue MemoryProvider::Unavailable, Brain::Extensions::Refused, Outbound::Refused, *Outbound::NETWORK_ERRORS => error
      Rails.error.report(error, handled: true, context: { cost_meter: true })
      @complete = false
    end

    # The server is asked only for what is not folded yet: the days after the newest folded one, from its next
    # midnight in the machine's zone to the month's end — the whole month when nothing is folded yet.
    def live_period
      start = @month
      if (latest = Memory::Usage.newest_server_day) && latest >= @month.to_date
        start = @month + (latest - @month.to_date + 1).days
      end

      start...(@period.end)
    end

    # The day the live trace still reaches, when it was read and the server keeps less than everything: the
    # server's trim line, `now` minus its retention, as a day. The fold's days prove themselves; the live window
    # answers only from this line on.
    def live_reach
      (@now - @retention_days.days).to_date if @live_read && @retention_days
    end

    def provider_class
      Memory::Provider.of(@provider)
    end

    def measured_note
      if rows.empty?
        I18n.t("memory.cost_meter.states.empty")
      elsif (unpriced = rows.count { it.cost.nil? }).positive?
        I18n.t("memory.cost_meter.states.partial", count: unpriced)
      else
        I18n.t("memory.cost_meter.states.measured")
      end
    end

    def row_as_json(row)
      { "kind" => row.kind, "operation" => row.operation, "model" => row.model.presence, "calls" => row.requests,
        "input_tokens" => row.input_tokens, "output_tokens" => row.output_tokens, "recorded" => row.recorded,
        "local" => row.price&.local? == true, "cost" => row.cost&.then { money(it) }, "price" => price_as_json(row.price) }
    end

    def price_as_json(price)
      if price
        { "input" => price.input&.to_s("F"), "output" => price.output&.to_s("F"), "request" => price.request&.to_s("F"),
          "source" => price.source, "measured_on" => price.measured_on&.to_s }
      end
    end

    # A money value as a plain decimal string with four places: cents are two, and the two more keep a month of
    # fractions of a cent from reading as zero.
    def money(value)
      BigDecimal(value.to_s).round(4).to_s("F")
    end
end
