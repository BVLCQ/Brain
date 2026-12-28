module OpportunityDrive
  # The documents of one opportunity in the `Fontes` of its folder: the originals linked to it or that back it, what Brain knows of each one's copy, what his
  # yes would do now, and why it would lead nowhere. Which documents may go up is the Core's to say.
  class Copies
    # What his yes would do now, as Entry::Plan.
    Plan = Data.define(:payload) do
      def to_h = payload
      def trouble = Brain::Extensions::DriveCopies.trouble(Entry::DOOR, payload)
      def lines = Brain::Extensions::DriveCopies.lines(payload)
      def digest = Brain::Extensions::DriveCopies.digest(payload)
    end

    attr_writer :around

    delegate :state, :url, :kept, to: :shelf
    delegate :code, :ended?, to: :entry

    def initialize(entry, last = {})
      @entry, @last = entry, last
    end

    def all = shelf.copies
    def any? = all.any? || kept.any?
    # The last send of one, whose words he reads beside it.
    def last(copy) = @last[[ entry.folder.id, copy.original ]]

    # Whether he may ask for this one now: the folder is there, the opportunity did not end, and the document goes up.
    def offered?(copy) = entry.there? && !ended? && copy.refusal.nil?

    # Whether Desfazer is offered: not for a copy that somebody edited, which stays.
    def undone?(copy) = copy.mine && copy.as_left != false

    def making(original)
      copy = find(original)
      plan(Brain::Extensions::DriveCopies.making(Entry::DOOR, code:, original: copy.original)) if copy && offered?(copy)
    end

    def removing(original) = plan(Brain::Extensions::DriveCopies.trashing(Entry::DOOR, code:, original:))

    # Why there is nothing to copy, while there is not.
    def refuse(original)
      copy = find(original)
      if ended? then Entry.refuse(:opportunity_copy_ended)
      elsif !entry.there? then Entry.refuse(:opportunity_copy_no_folder)
      elsif original.in?(kept) then Entry.refuse(:opportunity_copy_never)
      elsif copy.nil? then Entry.refuse(:opportunity_copy_not_a_source)
      else Entry.refuse(:opportunity_copy_does_not_go, why: copy.refusal.to_s)
      end
    end

    # What the page says of one when it is not simply there or missing.
    def note(copy)
      if copy.unsure then "unsure"
      elsif copy.state.in?(%w[ many moved ]) then copy.state
      elsif copy.unconfirmed then copy.unconfirmed
      elsif copy.mine && copy.as_left == false then "changed"
      elsif copy.differs then "differs"
      end
    end

    private
      attr_reader :entry

      def shelf = @around.shelf(entry.folder.id)
      def find(original) = all.find { it.original == original }
      def plan(payload) = payload && Plan.new(payload:)
  end
end
