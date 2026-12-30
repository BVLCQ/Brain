# Everything waiting for the owner, in one queue with one item anatomy (E-09, spec/04 §5): Brain 2's review.queue, a
# query over every source and no record of its own. Open proposals, open questions and the duplicate pairs nobody
# judged come in that order, then the items of the kinds the extensions that are on register (P2-12; the `focus`
# extension's plans, doors' payloads), in the order they were turned on; the exports he asked to send to Drive come before
# the extensions' (P6-03d), and feedback drafts join as their model lands. Its top items are Início's "Precisa de você".
class ReviewQueue
  # Brain 2's queue kinds, the ones the Core has so far.
  KINDS = %w[ proposal ask dupe export ].freeze
  # The word each kind takes in Revisão's address (`/revisao?tipo=perguntas`).
  FILTERS = { "proposal" => "propostas", "ask" => "perguntas", "dupe" => "duplicadas", "export" => "exportacoes" }.freeze

  # The anatomy every item shares: kind and code, title, why it is here, the effect if accepted, the provenance and
  # the source, when (its title and its why as Gate::Lines, since its decision is one press away: #72), and whether it may go in a batch (proposals only, D-08) or is a door (approved alone). `label`
  # names an extension's kind, from its own locale, and `extension` is the one it came from.
  Item = Data.define(:kind, :code, :title, :why, :effect, :prov, :source, :occurred_on, :batch_acceptable, :door, :record, :label, :extension) do
    def initialize(label: nil, extension: nil, **)
      super
    end

    # What the owner's yes to it writes and settles, worked out as his act whoever reads it: the open item prints its
    # lines and its control's ticket binds it (#102), and a relaying agent shows them to him. A question's is what "liberar
    # sempre" grants. Nil for an item no yes approves by itself (any other question, a door, an extension's), and for one
    # the model would refuse.
    def plan
      if kind == "dupe"
        record.merge_plan
      elsif kind == "proposal" && !door
        record.acceptance_plan
      elsif kind == "ask" && record.grant_for(Question::ALLOW_ALWAYS)
        record.answering(answer: Question::ALLOW_ALWAYS)
      end
    rescue Brain::Error::Validation
      nil
    end

    # The words under it that say how it is decided: the gate's, but for a yes that lets a title he ended come back, and for
    # an export, which is sent from here, and an extension's door, which is decided on its own page.
    def rule
      if kind == "export" then "send"
      elsif door && record.nil? then "door_page"
      else gate == "record" && record.opens ? "title_freed" : gate
      end
    end

    # A door's exact payload, as it would leave. An export's is read from its file, so only for whoever shows it.
    def payload = kind == "export" ? record.drive.text : effect

    # The same as the document it is, for a page (Gate::Document); nil when it is none, or nothing can leave.
    def document = (record.drive.document if kind == "export")

    # What he has to know before he decides, beside why it is here: an export's, of the Doc it would go to.
    def notes = kind == "export" ? record.drive.notes : []

    # The gate the owner's decision goes through (spec/04 §5): a door's exact payload, a plan change's structural gate,
    # a question's answer, a duplicate pair's merge or keep, a confirmation that only records his yes for a proposal
    # whose acceptance changes nothing, and a plain confirmation for the other proposals and for an extension's items.
    def gate
      case kind
      when "ask" then "answer"
      when "dupe" then "merge"
      else
        if door
          "exact_payload"
        elsif kind == "proposal" && record.kind == "mudar-plano"
          "structural"
        elsif kind == "proposal" && record.records_only?
          "record"
        else
          "confirm"
        end
      end
    end
  end

  # An item as a page shows it (Início, Revisão): how many days it has waited, its page (none for a duplicate pair,
  # which opens in Revisão), and the page of its source when the source is an original Brain holds.
  Entry = Data.define(:item, :age_days, :path, :source_path)

  attr_reader :kind

  # `kind` filters the items; the counts stay the whole queue's, for the badges. `items` are the whole queue's, already
  # scanned, for a queue of one kind to share (`of_kind`).
  def initialize(kind: nil, items: nil, unread: [])
    @all_items, @unread = items, unread
    @extension_kinds = Brain::Extensions.slots(:review_item_kind)

    if kind && kinds.exclude?(kind.to_s)
      raise Brain::Error::Validation.new(I18n.t("review_queue.kind_invalid", value: kind, kinds: kinds.join(", ")), field: "kind")
    end

    @kind = kind&.to_s
  end

  # This queue filtered by `kind`, reading the items it has already read: a page that shows one kind beside the shell's
  # counts scans the open tasks for duplicates once, not twice.
  def of_kind(kind)
    kind ? self.class.new(kind:, items: all_items, unread:) : self
  end

  # The Core's kinds, then those of the extensions that are on.
  def kinds
    KINDS + @extension_kinds.map(&:key)
  end

  # The extensions' kinds whose items could not be read (their registry entries): what waits there is not known, so no page says there is
  # nothing, and every count is of the others.
  def unread = all_items && @unread

  # The word each kind takes in the address, the extensions' kinds among them.
  def filters
    FILTERS.merge(@extension_kinds.to_h { [ it.key, it.attributes[:filter] ] })
  end

  def items
    kind ? all_items.select { it.kind == kind } : all_items
  end

  # The items of the kinds these extensions register: those that leave the queue when they are turned off, and come
  # back when they are turned on (O-06).
  def items_of(extensions)
    kinds = @extension_kinds.select { extensions.include?(it.extension) }.map(&:key)
    all_items.select { kinds.include?(it.kind) }
  end

  def top(limit = 5)
    items.first(limit)
  end

  # The items as pages show them, their held sources looked up together.
  def entries(items = self.items)
    held = Original.where(code: items.filter_map { Codes.parse(it.source) }).pluck(:code).to_set

    items.map do |item|
      Entry.new(item:, age_days: item.occurred_on && (Current.today - item.occurred_on).to_i, path: Nav.record_path(item.code) || ExtensionPage.record_path(item.code, on: item.extension),
        source_path: (Nav.record_path(item.source) if held.include?(Codes.parse(item.source))))
    end
  end

  # The item after `code` in the queue, or the first when `code` is not in it: where the owner goes next.
  def after(code)
    index = all_items.index { it.code == code }
    index ? all_items[index + 1] : all_items.first
  end

  def counts
    kinds.index_with { |kind| all_items.count { it.kind == kind } }
  end

  def total
    all_items.size
  end

  def batch_acceptable
    all_items.count(&:batch_acceptable)
  end

  def doors
    all_items.count(&:door)
  end

  def empty?
    all_items.empty?
  end

  private
    def all_items
      @all_items ||= [
        *Proposal.pending.includes(:target, :into).order(:code).map(&:review_item),
        *Question.pending.order(:code).map(&:review_item),
        *DuplicatePair.unjudged.map(&:review_item),
        *Export::Drive.waiting.map(&:review_item),
        *@extension_kinds.flat_map { extension_items(it) }
      ]
    end

    # An extension's waiting items in the queue's anatomy, never batch-accepted (D-08), each with a code of one of the
    # extension's own record types, or, for one that keeps none, of those of the extensions it requires. A failing kind, or one that answers anything else, is reported and leaves the queue
    # without its items, which `unread` says: the badge on every page counts the queue, so one extension never breaks it.
    def extension_items(entry)
      label = I18n.t(entry.attributes[:label])
      prefixes = ExtensionPage.record_types_of(entry.extension).map { it.attributes[:prefix] }

      Brain::Extensions.asking(entry.extension) { entry.attributes[:items].constantize.call.to_a }.map do |item|
        raise ArgumentError, "#{item.class} is not a Brain::Extensions::ReviewItem" unless item.is_a?(Brain::Extensions::ReviewItem)
        unless (sequence, = Codes.split(item.code)) && prefixes.include?(sequence)
          raise ArgumentError, "#{entry.extension} puts #{item.code} in Revisão, which is not a code of its own record types, nor of the ones it is about"
        end

        Item.new(kind: entry.key, code: item.code, title: Gate::Line.theirs(item.title), why: (Gate::Line.theirs(item.why) if item.why.present?), effect: item.door ? item.effect : extension_effect(entry.extension, item.effect), prov: item.prov,
          source: item.source, occurred_on: item.occurred_on, batch_acceptable: false, door: item.door, record: nil, label:, extension: entry.extension)
      end
    rescue StandardError => error
      Rails.error.report(error, handled: true, context: { extension: entry.extension, review_item_kind: entry.key })
      @unread += [ entry ]
      []
    end

    # What his yes would do, in the extension's words, said to be the extension's. A door's is its exact payload.
    def extension_effect(extension, effect)
      Gate::Line.say("gates.line.extension_effect", extension: Brain::Extensions.registry.manifest(extension)&.title || extension, effect:) if effect.present?
    end
end
