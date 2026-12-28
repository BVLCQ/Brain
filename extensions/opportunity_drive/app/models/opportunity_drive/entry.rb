module OpportunityDrive
  # One opportunity and its folder: what Brain knows of it, what his yes would do now, and why it would lead nowhere.
  class Entry
    DOOR = "opportunity_drive"
    # The stages an opportunity ends in: a new folder is not offered for one (closing is J-08's, part f).
    ENDED = %w[ entregue descartada ].freeze
    ENDED_NOTES = { "unsure" => "unsure_ended", "many" => "many_ended", "moved" => "moved_ended" }.freeze
    # What the page says when there is nothing to make for one that is open.
    UNMADE_NOTES = { opportunity_folder_untitled: "untitled", opportunity_folder_inside: "inside" }.freeze
    # A folder Brain never had to do with.
    NONE = Brain::Extensions::Drive::Folder.new(state: "none", id: nil, mine: false, unsure: false, seen_at: nil, url: nil)

    # What his yes would do now: what the gate shows him and binds, or why he is not asked (`trouble`).
    Plan = Data.define(:payload) do
      def to_h = payload
      def trouble = Brain::Extensions::Drive.trouble(DOOR, payload)
      def lines = Brain::Extensions::Drive.lines(payload)
      def destination = Brain::Extensions::Drive.destination(payload)
      def digest = Brain::Extensions::Drive.digest(payload)
    end

    attr_reader :opportunity, :folder, :last, :one_pager, :copies

    delegate :state, :there?, :mine, :unsure, to: :folder

    class << self
      # Every opportunity that has a folder, or may have one, in code order.
      def all
        folders, sent = Brain::Extensions::Drive.folders(DOOR), Brain::Extensions::Drive.last(DOOR)
        pages, asked = Brain::Extensions::OnePagers.pages(DOOR), Brain::Extensions::OnePagers.last(DOOR)
        copied = Brain::Extensions::DriveCopies.last(DOOR)
        Brain::Extensions.records("opportunities.opportunity").map do |opportunity|
          code = opportunity["code"]
          new(opportunity, folders[code] || NONE, sent[code], page: pages[code], page_sent: asked[code], copied:)
        end.select(&:listed?).then { together(it) }
      end

      # Those a folder may be made for: the ones that did not end.
      def still_open = Brain::Extensions.records("opportunities.opportunity").reject { it["status"].in?(ENDED) }.map { { code: it["code"], title: it["title"] } }

      def find!(code)
        opportunity = Brain::Extensions.find_record(code)
        refuse(:opportunity_folder_unknown) unless opportunity && opportunity["code"].start_with?("OPP-")

        code = opportunity["code"]
        together([ new(opportunity, Brain::Extensions::Drive.folders(DOOR)[code] || NONE, page: Brain::Extensions::OnePagers.pages(DOOR)[code]) ]).sole
      end

      # What their one-pagers and their copies read is read once for all of them.
      def together(entries)
        around = Around.new(entries.map(&:opportunity)).tap { it.one_pagers = entries.map(&:one_pager) }
        around.with_folder = entries.select(&:there?)
        entries.each { it.one_pager.around = it.copies.around = around }
      end

      # No field is named: the code is a hidden one, and a form shows a named field's refusal beside it.
      def refuse(reason, **values) = raise(Brain::Extensions::Refused.new(reason, **values))
    end

    def initialize(opportunity, folder, last = nil, page: nil, page_sent: nil, copied: {})
      @opportunity, @folder, @last = opportunity, folder, last
      @one_pager, @copies = OnePager.new(self, page, page_sent), Copies.new(self, copied)
    end

    def code = opportunity["code"]
    def title = opportunity["title"]
    def status = opportunity["status"]
    def ended? = status.in?(ENDED)
    def listed? = !ended? || there? || unsure || state.in?(%w[ many moved ])

    # `making` is nil with no root, for an opportunity that ended, for a title with nothing to see, and in a root that is its own folder; `removing` for a folder Brain did not make.
    def making = @making ||= (plan(Brain::Extensions::Drive.making(DOOR, code:, title:)) unless ended?)
    def removing = @removing ||= (plan(Brain::Extensions::Drive.trashing(DOOR, code:)) if mine)

    # Why there is nothing to make, while there is not.
    def unmade
      if ended? then :opportunity_folder_ended
      elsif Brain::Extensions::Drive.root(DOOR).nil? then :opportunity_folder_no_root
      else Brain::Extensions::Drive.inside_itself?(DOOR, code:) ? :opportunity_folder_inside : :opportunity_folder_untitled
      end
    end

    # What the page says of the folder when it is not simply there or missing. Of an opportunity that ended it asks for nothing: no button here
    # would take it.
    def note
      doubt = unsure ? "unsure" : state.presence_in(%w[ many moved ])
      if ended? then ENDED_NOTES[doubt]
      else doubt || (UNMADE_NOTES[unmade] unless making)
      end
    end

    # The last send's words may ask for another: they are shown while there is one to press.
    def acts? = [ making, removing ].any?

    private
      def plan(payload) = payload && Plan.new(payload:)
  end
end
