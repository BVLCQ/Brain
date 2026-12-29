module OpportunityDrive
  # What the one-pagers of some opportunities are made of beyond their own fields: each thing is read once for all of them, when the first one asks, so a page
  # costs the same however many it lists.
  class Around
    NO_SHELF = Brain::Extensions::DriveCopies::Shelf.new(state: nil, url: nil, copies: [], kept: [])

    def initialize(opportunities) = @opportunities = opportunities
    attr_writer :one_pagers, :with_folder

    def area(slug) = (@areas ||= Brain::Extensions::Areas.all.to_h { [ it.slug, it.name ] })[slug]
    def nodes = @nodes ||= Brain::Extensions::Planning.nodes(all("goal_code", "project_code", "deliverable_code"))
    def process(code) = code && (@processes ||= Brain::Extensions.find_records(all("process_code")))[Brain::Extensions.code(code)]
    def links(code) = (@links ||= Brain::Extensions::Docs.of_each(all("code"))).fetch(code, [])
    def syncing(code) = (@syncing ||= Brain::Extensions::OnePagers.syncing(@one_pagers.filter_map(&:to_sync)))[code]
    # The lines of the Resumos he left as they are, each with the digest of what he was asked.
    def left = @left ||= Brain::Extensions::OnePagers.left(Entry::DOOR)
    # The originals of an opportunity are the ones linked to it and its evidence: only of those whose folder is there.
    def shelf(folder)
      @shelves ||= Brain::Extensions::DriveCopies.of_each(Entry::DOOR, @with_folder.to_h { [ it.folder.id, links(it.code).map(&:ref) + it.opportunity["evidence"].to_a ] })
      @shelves.fetch(folder, NO_SHELF)
    end

    private
      def all(*fields) = @opportunities.flat_map { it.values_at(*fields) }.compact.uniq
  end
end
