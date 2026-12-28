module OpportunityDrive
  # What the one-pagers of some opportunities are made of beyond their own fields: each thing is read once for all of them, when the first one asks, so a page
  # costs the same however many it lists.
  class Around
    def initialize(opportunities) = @opportunities = opportunities
    attr_writer :one_pagers

    def area(slug) = (@areas ||= Brain::Extensions::Areas.all.to_h { [ it.slug, it.name ] })[slug]
    def nodes = @nodes ||= Brain::Extensions::Planning.nodes(all("goal_code", "project_code", "deliverable_code"))
    def process(code) = code && (@processes ||= Brain::Extensions.find_records(all("process_code")))[Brain::Extensions.code(code)]
    def links(code) = (@links ||= Brain::Extensions::Docs.of_each(all("code"))).fetch(code, [])
    def syncing(code) = (@syncing ||= Brain::Extensions::OnePagers.syncing(@one_pagers.filter_map(&:to_sync)))[code]

    private
      def all(*fields) = @opportunities.flat_map { it.values_at(*fields) }.compact.uniq
  end
end
