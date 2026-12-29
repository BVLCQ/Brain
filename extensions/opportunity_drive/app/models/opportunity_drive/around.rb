module OpportunityDrive
  # What the one-pagers of some opportunities are made of beyond their own fields: each thing is read once for all of them, when the first one asks, so a page
  # costs the same however many it lists.
  class Around
    NO_SHELF = Brain::Extensions::DriveCopies::Shelf.new(state: nil, url: nil, copies: [], kept: [])

    def initialize(opportunities) = @opportunities = opportunities
    # `pages` are the one-pagers the door ever had to do with, by the opportunity's code, `folders` the same of the folders, whatever opportunities these are.
    attr_writer :one_pagers, :with_folder, :pages, :folders

    def area(slug) = (@areas ||= Brain::Extensions::Areas.all.to_h { [ it.slug, it.name.squish ] })[slug]
    # A node of the plan, and a process, as whoever reads a one-pager knows them, or nil: a title among Brain's words is on one line, whatever breaks a line in it.
    def node(code) = nodes[code]&.then { titled(it.code, it.title) }
    # What happened to an opportunity, the oldest first.
    def history(code) = histories.fetch(code)
    def process(code) = code && (@processes ||= Brain::Extensions.find_records(all("process_code")))[Brain::Extensions.code(code)]&.then { titled(it["code"], it["title"]) }
    def links(code) = (@links ||= Brain::Extensions::Docs.of_each(all("code"))).fetch(code, [])
    def syncing(code) = (@syncing ||= Brain::Extensions::OnePagers.syncing(@one_pagers.filter_map(&:to_sync), addresses: ->(codes) { addresses(codes) }))[code]
    def adding(code) = (@adding ||= Brain::Extensions::OnePagers.upgrading(@one_pagers.filter_map { it.to_sync if it.lacking.any? }, addresses: ->(codes) { addresses(codes) }))[code]
    # Where the one-pagers of these codes are, for the ones that name them in a text: the one he linked, or the one the last look saw in the folder that is there.
    def addresses(codes)
      codes = codes.select { it.start_with?("OPP-") }
      linked = Brain::Extensions::Docs.of_each(codes).to_h { |code, links| [ code, OnePager.linked_in(links, but: @pages[code]&.id) ] }
      codes.index_with { linked[it] || (@pages[it].url if @folders[it]&.there? && @pages[it]&.there?) }.compact
    end
    # The lines of the Resumos he left as they are, each with the digest of what he was asked.
    def left = @left ||= Brain::Extensions::OnePagers.left(Entry::DOOR)
    # The originals of an opportunity are the ones linked to it and its evidence: only of those whose folder is there.
    def shelf(folder)
      @shelves ||= Brain::Extensions::DriveCopies.of_each(Entry::DOOR, @with_folder.to_h { [ it.folder.id, links(it.code).map(&:ref) + it.opportunity["evidence"].to_a ] })
      @shelves.fetch(folder, NO_SHELF)
    end

    private
      def titled(code, title) = "#{code}: #{title.to_s.squish}"
      # Of a list, those of the ones that have a one-pager to keep in step: the others are asked for nothing that reads one.
      def histories = @histories ||= Brain::Extensions.histories(@opportunities.one? ? all("code") : @one_pagers.select { it.page.there? }.map(&:code))
      # Those the opportunities are in now, and those their history names.
      def nodes = @nodes ||= Brain::Extensions::Planning.nodes(all("goal_code", "project_code", "deliverable_code") + histories.values.flatten.flat_map { Evolution.nodes_in(it) }.uniq)
      def all(*fields) = @opportunities.flat_map { it.values_at(*fields) }.compact.uniq
  end
end
