# The monthly cost meter (P5-09, H-01, spec/05 §7; Brain 2's `memory cost`): what the memory cost this month, by
# operation, in US dollars, computed here from recorded usage and the provider's measured prices. Nothing in it is an
# input or the LLM's own figure: the memory provider answers what its server recorded (MemoryProvider#usage) and the
# price of each model (MemoryProvider::Price, Hindsight::Prices), and the cost is tokens × price. The decider Brain
# calls itself is counted from the egress register, which holds every call and no token: a local one costs nothing,
# and a hosted one says "custo não estimado" until P5-09b records its tokens.
#
# The month is the calendar month in the machine's zone (B-14). A state says how the reading went, and a state never
# shows a number in place of one it could not compute:
#
# - `off`: memory is none; nothing runs and nothing costs;
# - `local`: the server did not answer and nothing that runs can cost (every slot is on this machine): zero is a
#   certainty, not a reading;
# - `measured`: the rows, their costs and their total, `complete` only when every row is priced and every call read;
# - `unavailable`: the server did not answer and something can cost;
# - `unsupported`: the provider on does not record its usage.
#
# A server that keeps less than the month so far of its record says so through `covered_since`, and the reading is not
# complete before that day. The server is asked whenever memory runs, so a slot the owner turned cloud and back this
# month is still counted; the call is listed in the egress register, as every call is.
class Memory::CostMeter
  STATES = %w[ off local measured unavailable unsupported ].freeze

  CURRENCY = "USD"

  # The decider's calls, as the egress register holds them: the purpose they leave under and the question they ask.
  DECIDER_PURPOSE = "memory.decider"
  DECIDER_QUESTION = "same_task"

  # The rows in the order the card lists them: what the LLM wrote first, then the vectors, the reranker, the server's
  # own decisions and the decider Brain calls.
  KIND_ORDER = %w[ llm embedding rerank decision decider ].freeze

  MemoryProvider = Brain::Extensions::MemoryProvider

  # How a call fails on the way: the connection refused or reset, a timeout, a closed socket.
  NETWORK_ERRORS = [ Timeout::Error, SystemCallError, SocketError, IOError ].freeze

  attr_reader :month, :mode, :state, :rows, :retention_days, :complete

  def initialize(setup: MemorySetup.current, provider: Memory.provider, now: Current.time)
    @setup, @provider, @now = setup, provider, now
    @month = now.beginning_of_month
    @period = @month...@month.next_month
    @rows, @retention_days, @complete = [], nil, true
    @mode = @setup.mode
    @state = read
  end

  # The month's cost in US dollars: the sum of the priced rows (one without a price adds nothing, and the note says
  # the total is partial). Zero is certain when nothing runs or nothing can cost; nil when nothing could be read.
  def total
    case state
    when "off", "local" then BigDecimal(0)
    when "measured" then rows.sum { it.cost || 0 }
    end
  end

  def calls
    rows.sum(&:requests)
  end

  # Whether the total is the whole month's cost: every call was read, every row has a price, and the server's record
  # reaches back to the first day of the month. Nothing that cannot cost needs estimating.
  def complete?
    if state == "measured"
      complete && rows.all?(&:cost) && covered_since.nil?
    else
      %w[ off local ].include?(state)
    end
  end

  # The first day the server's record still reaches, when it keeps less than the month so far.
  def covered_since
    if retention_days && (since = @now - retention_days.days) > @month
      since.to_date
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
      if mode == "none"
        "off"
      elsif (metering = provider_class).nil?
        "unsupported"
      elsif !metering.respond_to?(:usage)
        "unsupported"
      else
        measured(metering.usage(period: @period, setup: @setup.snapshot))
      end
    rescue MemoryProvider::Unavailable, Brain::Extensions::Refused, Outbound::Refused, *NETWORK_ERRORS => error
      Rails.error.report(error, handled: true, context: { cost_meter: true })
      @setup.egress.empty? ? "local" : "unavailable"
    end

    def measured(log)
      unless log.is_a?(MemoryProvider::UsageLog)
        raise MemoryProvider::Unavailable, "#{provider_class} answered a #{log.class} to usage"
      end

      @retention_days, @complete = log.retention_days, log.complete
      @rows = (log.rows + decider_rows).sort_by { |row| [ KIND_ORDER.index(row.kind) || KIND_ORDER.size, row.operation.to_s, row.model ] }

      "measured"
    end

    # The calls Brain made to the decider this month, from the register: local ones cost nothing, hosted ones are not
    # estimated, as the register never holds a token. A refused call is not a call.
    def decider_rows
      EgressEntry.where(purpose: DECIDER_PURPOSE, allowed: true, created_at: @period).group(:classification).count.map do |place, calls|
        MemoryProvider::Usage.new(kind: "decider", operation: DECIDER_QUESTION, model: @setup.model_of("decider"), requests: calls,
          input_tokens: 0, output_tokens: 0, price: place == "local" ? MemoryProvider::Price.local : nil, recorded: "calls")
      end
    end

    def provider_class
      @provider&.attributes&.fetch(:provider)&.constantize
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
