module OpportunityDrive
  # One opportunity's one-pager: what Brain knows of it, what his yes would do now, and why it would lead nowhere. The Resumo is Brain's, from the
  # opportunity; the Detalhamento comes with the request, and is kept nowhere before his yes.
  class OnePager
    # What his yes would do now, as Entry::Plan.
    Plan = Data.define(:payload) do
      def to_h = payload
      def trouble = Brain::Extensions::OnePagers.trouble(Entry::DOOR, payload)
      def lines = Brain::Extensions::OnePagers.lines(payload)
      def digest = Brain::Extensions::OnePagers.digest(payload)
    end

    NONE = Brain::Extensions::OnePagers::Page.new(state: "none", id: nil, mine: false, unsure: false, detailed: false, seen_at: nil, url: nil)
    # A link to a file of his that is no Google Doc's id, or its address.
    DOC = %r{\A(?:https://docs\.google\.com/document/d/)?(?<id>[A-Za-z0-9_-]{10,})(?:[/?#]|\z)}

    attr_reader :entry, :page, :last

    delegate :code, :title, :opportunity, :ended?, to: :entry
    delegate :state, :mine, :unsure, :detailed, to: :page

    def initialize(entry, page = nil, last = nil)
      @entry, @page, @last = entry, page || NONE, last
    end

    # One he linked to the opportunity himself, or that came from Brain 2, is its one-pager: Brain makes no other, and writes nothing in it.
    def linked
      return @linked if defined?(@linked)

      @linked = Brain::Extensions::Docs.of(code).select { it.kind == "one-pager" }.filter_map { DOC.match(it.ref) }.first&.then { format(Brain::Extensions::OnePagers::ADDRESS, it[:id]) }
      @linked = nil if page.id && @linked&.include?(page.id)
      @linked
    end

    def url = linked || page.url
    def there? = linked.present? || page.there?

    # Whether he may ask for one now: the folder is there, the opportunity did not end, and there is no other one-pager.
    def offered? = entry.there? && !ended? && linked.nil?

    def making(detail)
      return unless offered?

      summary = Summary.new(opportunity)
      Brain::Extensions::OnePagers.making(Entry::DOOR, code:, title:, head: summary.head, body: summary.body, detail:)&.then { Plan.new(payload: it) }
    end

    def removing = @removing ||= Brain::Extensions::OnePagers.trashing(Entry::DOOR, code:)&.then { Plan.new(payload: it) }

    # Why there is nothing to make, while there is not.
    def unmade(detail)
      if ended? then :opportunity_page_ended
      elsif linked then :opportunity_page_linked
      elsif !entry.there? then :opportunity_page_no_folder
      elsif detail.blank? && !detailed then :opportunity_page_no_detail
      else :opportunity_page_unreadable
      end
    end

    # What the page says of it when it is not simply there or missing.
    def note
      doubt = unsure ? "unsure" : state.presence_in(%w[ empty many moved ])
      ended? ? ("ended" if doubt) : doubt
    end
  end
end
