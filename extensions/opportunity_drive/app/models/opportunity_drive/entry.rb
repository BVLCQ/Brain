module OpportunityDrive
  # One opportunity and its folder: what Brain knows of it, what his yes would do now, and why it would lead nowhere.
  class Entry
    DOOR = "opportunity_drive"
    # The stages an opportunity ends in, and how its folder is closed then (J-08): a new one is not offered.
    CLOSED_AS = { "entregue" => "done", "descartada" => "trash" }.freeze
    ENDED = CLOSED_AS.keys.freeze
    # What moves a stage: a yes to close, and what he put aside, count only until the next one.
    MOVES = %w[ opportunity_status_changed ].freeze
    # A press on its new name, or a yes to it, counts until the title, or the stage, changes again. A dropped one's folder goes to the trash, and keeps its name.
    TITLED = %w[ opportunity_renamed opportunity_promoted ].concat(MOVES).freeze
    UNNAMED = "descartada"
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

    # The same, of what closes the folder.
    ClosingPlan = Data.define(:payload) do
      def to_h = payload
      def act = payload["act"]
      def trouble = Brain::Extensions::Closings.trouble(DOOR, payload)
      def lines = Brain::Extensions::Closings.lines(payload)
      def destination = Brain::Extensions::Closings.destination(payload)
      def digest = Brain::Extensions::Closings.digest(payload)
    end

    # The same, of what changes its name, and its one-pager's.
    RenamingPlan = Data.define(:payload) do
      def to_h = payload
      def trouble = Brain::Extensions::Renames.trouble(DOOR, payload)
      def lines = Brain::Extensions::Renames.lines(payload)
      def changes = Brain::Extensions::Renames.changes(payload)
      def destination = Brain::Extensions::Renames.destination(payload)
      def digest = Brain::Extensions::Renames.digest(payload)
    end

    attr_reader :opportunity, :folder, :last, :one_pager, :copies, :closing, :renaming

    delegate :state, :there?, :mine, :unsure, to: :folder

    class << self
      # Every opportunity that has a folder, or may have one, in code order.
      def all
        folders, sent = Brain::Extensions::Drive.folders(DOOR), Brain::Extensions::Drive.last(DOOR)
        pages, asked = Brain::Extensions::OnePagers.pages(DOOR), Brain::Extensions::OnePagers.last(DOOR)
        copied = Brain::Extensions::DriveCopies.last(DOOR)
        opportunities = Brain::Extensions.records("opportunities.opportunity")
        closings, renames = closings_of(opportunities), renames_of(opportunities)
        opportunities.map do |opportunity|
          code = opportunity["code"]
          new(opportunity, folders[code] || NONE, sent[code], page: pages[code], page_sent: asked[code], copied:, closing: closings[code], renaming: renames[code])
        end.select(&:listed?).then { together(it, folders:, pages:) }
      end

      # Those a folder may be made for: the ones that did not end.
      def still_open = Brain::Extensions.records("opportunities.opportunity").reject { it["status"].in?(ENDED) }.map { { code: it["code"], title: it["title"] } }

      def find!(code)
        opportunity = Brain::Extensions.find_record(code)
        refuse(:opportunity_folder_unknown) unless opportunity && opportunity["code"].start_with?("OPP-")

        code, folders, pages = opportunity["code"], Brain::Extensions::Drive.folders(DOOR), Brain::Extensions::OnePagers.pages(DOOR)
        together([ new(opportunity, folders[code] || NONE, page: pages[code], closing: closings_of([ opportunity ])[code], renaming: renames_of([ opportunity ])[code]) ], folders:, pages:).sole
      end

      def closings_of(opportunities)
        Brain::Extensions::Closings.of_each(DOOR, opportunities.to_h { [ it["code"], CLOSED_AS[it["status"]] ] }.compact, moves: MOVES)
      end

      def renames_of(opportunities)
        Brain::Extensions::Renames.of_each(DOOR, opportunities.reject { it["status"] == UNNAMED }.to_h { [ it["code"], it["title"] ] }, moves: TITLED)
      end

      # What their one-pagers and their copies read is read once for all of them.
      def together(entries, folders:, pages:)
        around = Around.new(entries.map(&:opportunity)).tap { it.one_pagers = entries.map(&:one_pager) }
        around.with_folder, around.folders, around.pages = entries.select(&:there?), folders, pages
        entries.each { it.one_pager.around = it.copies.around = around }
      end

      # No field is named: the code is a hidden one, and a form shows a named field's refusal beside it.
      def refuse(reason, **values) = raise(Brain::Extensions::Refused.new(reason, **values))
    end

    def initialize(opportunity, folder, last = nil, page: nil, page_sent: nil, copied: {}, closing: nil, renaming: nil)
      @opportunity, @folder, @last, @closing, @renaming = opportunity, folder, last, closing, renaming
      @one_pager, @copies = OnePager.new(self, page, page_sent), Copies.new(self, copied)
    end

    def code = opportunity["code"]
    def title = opportunity["title"]
    def status = opportunity["status"]
    def ended? = status.in?(ENDED)
    def listed? = !ended? || there? || unsure || state.in?(%w[ many moved ]) || trashed.present?

    # What his next yes would do to close its folder, and to undo that; nil with nothing left to do.
    def to_close = @to_close ||= closing&.payload&.then { ClosingPlan.new(payload: it) }
    def to_reopen = @to_reopen ||= closing&.back&.then { ClosingPlan.new(payload: it) }
    # The same, to give it, and its one-pager, the name the title has now, and to put back the ones of before; `to_rename_over` when somebody else gave the names of now,
    # which only his yes to those very ones changes.
    def new_names = @new_names ||= renaming&.payload&.then { RenamingPlan.new(payload: it) }
    def to_rename = (new_names unless his_names?)
    def to_rename_over = (new_names if his_names?)
    def his_names? = renaming&.whose == "his"
    def to_rename_back = @to_rename_back ||= renaming&.back&.then { RenamingPlan.new(payload: it) }
    # How the page asks for his yes over a name that is not Brain's, and what it says under a press that needs none.
    def rename_asked = renaming.renamed_since? ? "his" : "found"
    def rename_note = renaming.whose == "brain" && renaming.marked? ? "brain_done" : renaming.whose
    # Whether its closing waits for him, and whether he put it aside.
    def closing_waits? = closing&.waits? == true
    def aside? = closing&.aside == true
    # The folder that is in Drive's trash since Brain asked for it, while Drive keeps it.
    def trashed = closing&.out&.then { it unless it.gone || it.until < Brain::Extensions.now.to_date }
    # Whether its folder, or its one-pager, has the mark of a closed one: the way back of either is only to be had without it.
    def marked? = closing.present? && (closing.done || closing.by_brain)

    def undoable? = mine && !marked?

    # `making` is nil with no root, for an opportunity that ended, for a title with nothing to see, and in a root that is its own folder; `removing` for a folder Brain did not make.
    def making = @making ||= (plan(Brain::Extensions::Drive.making(DOOR, code:, title:)) unless ended?)
    def removing = @removing ||= (plan(Brain::Extensions::Drive.trashing(DOOR, code:)) if undoable?)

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
    def acts? = [ making, removing, to_close, to_reopen, new_names, to_rename_back ].any?

    private
      def plan(payload) = payload && Plan.new(payload:)
  end
end
