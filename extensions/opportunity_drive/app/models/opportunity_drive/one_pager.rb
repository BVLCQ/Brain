module OpportunityDrive
  # One opportunity's one-pager: what Brain knows of it, what his yes would do now, and why it would lead nowhere. The Resumo is Brain's, from the
  # opportunity; the Detalhamento comes with the request, and is kept nowhere before his yes.
  class OnePager
    # What his yes would do now, as Entry::Plan. `changes` are the lines a sync would write, `[label, text]`.
    Plan = Data.define(:payload) do
      def to_h = payload
      def changes = Brain::Extensions::OnePagers.changes(payload)
      def trouble = Brain::Extensions::OnePagers.trouble(Entry::DOOR, payload)
      def lines = Brain::Extensions::OnePagers.lines(payload)
      def digest = Brain::Extensions::OnePagers.digest(payload)
    end

    NONE = Brain::Extensions::OnePagers::Page.new(state: "none", id: nil, mine: false, unsure: false, detailed: false, same: false, writable: false, unsettled: false, in_doubt: false, apart: {}, suggestions: [], seen_at: nil, url: nil, written_at: nil, known: nil)
    # The rows that are a field of the opportunity as he wrote it: Brain can come to say what is in the document. Any other it builds itself.
    WORDS = %w[ problema sugestao ].freeze
    # The one that comes from what happened to it, which nobody corrects.
    HISTORY = "evolucao"
    TITLE = "titulo"
    # What a link to one is called in the opportunity's documents.
    KIND = "one-pager"
    # The address of any file on Drive: what he linked may be no Google Doc.
    ADDRESS = "https://drive.google.com/open?id=%s"

    attr_reader :entry, :page, :last
    attr_writer :around

    delegate :code, :title, :opportunity, :ended?, to: :entry
    delegate :state, :mine, :unsure, :detailed, :same, :writable, :unsettled, to: :page

    def initialize(entry, page = nil, last = nil)
      @entry, @page, @last = entry, page || NONE, last
    end

    # One he linked to the opportunity himself, or that came from Brain 2, is its one-pager: Brain makes no other, and writes nothing in it.
    def linked
      return @linked if defined?(@linked)

      @linked = self.class.linked_in(@around.links(code), but: page.id)
    end

    # The address of the first one-pager on Drive among an opportunity's links, but one, or nil.
    def self.linked_in(links, but: nil) = links.select { it.kind == KIND }.filter_map(&:drive_id).without(but).first&.then { format(ADDRESS, it) }

    # One he linked that is not on Drive, by its name: no agent finds it there, so it is no reason to make none, and the page says so.
    def linked_elsewhere = links.find { it.drive_id.nil? }&.label

    def url = linked || page.url
    def there? = linked.present? || page.there?

    # Whether he may ask for one now: the folder is there, the opportunity did not end, and there is no other one-pager.
    def offered? = entry.there? && !ended? && linked.nil?

    # What his yes to keep its Resumo in step would do: it is the one Brain wrote, and he linked no other. An opportunity that ended has its last stage to say.
    def syncing
      return @syncing if defined?(@syncing)

      @syncing = @around.syncing(code)&.then { Plan.new(payload: it) }
    end

    # With another one linked it is only looked at, and only while nobody knows if the last writing went in: the Desfazer waits for that look.
    def to_sync
      @to_sync ||= { page:, code:, title:, head: summary.head, body: summary(written_at: page.written_at).body, look: linked.present? } if page.there? && mine && (linked.nil? || page.in_doubt)
    end

    # The rows a version of Brain brought after it wrote this one, by their names; what his yes to put them there would do, and why Brain puts none there now, in words.
    def lacking = linked.nil? && to_sync ? Brain::Extensions::OnePagers.lacking(page, to_sync[:body]) : []
    def adding = lacking.any? ? @adding ||= @around.adding(code)&.then { Plan.new(payload: it) } : nil
    def barred = (Brain::Extensions::OnePagers.barred(page) if lacking.any?)
    def unadded
      if lacking.any? then :opportunity_page_rows_barred
      else linked || to_sync.nil? ? :opportunity_page_rows_nowhere : :opportunity_page_rows_none
      end
    end

    # The lines of the Resumo that are his now: each with its label, why (the reason, and in words), what Brain has for it, what he can do, the digest of all that, and whether he left it as it is, so that
    # nothing more is asked of him about it.
    Apart = Data.define(:row, :label, :reason, :why, :text, :way, :digest, :left) do
      # As Brain left it again, after he left it as it is: it is not written until he says so.
      def resumed? = reason == "resumed"
    end

    def apart
      page.apart.filter_map do |row, why|
        _, label, _, text = syncing&.payload.to_h["rows"]&.assoc(row)
        next unless label

        digest = Brain::Extensions::OnePagers.question(page, row, text)
        Apart.new(row:, label:, reason: why.reason, why: why.words, text:, way: way(row, why.reason), digest:, left: @around.left[[ code, row ]] == digest)
      end
    end
    def asked = apart.reject(&:left)
    def left = apart.select(&:left)

    # The suggestions Brain left in the one it wrote, while that is the one that counts.
    def suggestions = linked ? [] : page.suggestions
    # Whether one may be left there now, and what his yes to this text would do; with a blank one, what his yes to a look at the ones left before would.
    def suggestible? = page.there? && mine && linked.nil? && !ended? && page.written_at.present?
    def suggesting(text = nil) = (Brain::Extensions::OnePagers.suggesting(page, code:, text:, addresses: ->(codes) { @around.addresses(codes) })&.then { Plan.new(payload: it) } if suggestible?)
    def looking? = suggestible? && suggestions.any?(&:watched?)
    def looking = (suggesting if looking?)

    # Why there is nothing to leave, while there is not.
    def unsuggested
      if ended? then :opportunity_page_suggest_ended
      else suggestible? ? :opportunity_page_no_suggestion : :opportunity_page_suggest_nowhere
      end
    end

    def making(detail)
      return unless offered?

      Brain::Extensions::OnePagers.making(Entry::DOOR, code:, title:, head: summary.head, body: summary.body, detail:, addresses: ->(codes) { @around.addresses(codes) })&.then { Plan.new(payload: it) }
    end

    # Not while the folder is closed: its name is no longer the one Brain gave it.
    def undoable? = mine && !entry.marked?
    def removing = @removing ||= (Brain::Extensions::OnePagers.trashing(page, code:)&.then { Plan.new(payload: it) } if undoable?)

    # Why there is nothing to make, while there is not.
    def unmade(detail)
      if ended? then :opportunity_page_ended
      elsif linked then :opportunity_page_linked
      elsif !entry.there? then :opportunity_page_no_folder
      elsif detail.blank? && !detailed then :opportunity_page_no_detail
      else :opportunity_page_unreadable
      end
    end

    # Whether his next yes writes one: the one that is there, or was, is looked at again first, and may be all there is to do.
    def next_writes? = state == "none" || writable

    # What the page says of it when it is not simply there or missing.
    def note
      doubt = unsure ? "unsure" : (empty_note || state.presence_in(%w[ many moved ]))
      ended? ? ("ended" if doubt) : doubt
    end

    private
      # One about to be written is of today, whatever was written before it.
      def summary(written_at: nil) = Summary.new(opportunity, @around, written_at:)
      def links = @links ||= @around.links(code).select { it.kind == KIND }

      # He is asked which one counts only where Brain can come to say his.
      def way(row, reason)
        key = case reason
        when "edited" then row.in?(WORDS) ? "edited" : (row == HISTORY ? "told" : "built")
        when "misplaced" then row == TITLE ? "misplaced_title" : "misplaced"
        else reason
        end
        I18n.t(key, scope: "opportunity_drive.page.one_pager.apart.ways")
      end

      # Brain writes in the empty one it made, and in no other: one it has no record of, or one that had a text already.
      def empty_note
        return unless state == "empty"

        if writable then unsettled ? "empty_unsettled" : "empty"
        else mine ? "emptied" : "empty_unrecorded"
        end
      end
  end
end
