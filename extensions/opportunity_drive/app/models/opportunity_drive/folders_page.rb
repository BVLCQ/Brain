module OpportunityDrive
  # `/portfolio/pastas` (spec/06 §7, the owner's pick B of `drive-pastas`): a card for each folder that waits for his yes, with exactly what goes to
  # Drive, and those that are there. One opportunity's is at `/portfolio/pastas/OPP-0001`.
  class FoldersPage
    PATH = "/portfolio/pastas"
    DOORS = "/configuracoes/portas?porta=opportunity_drive"
    ROUTINE = "/configuracoes/rotina"
    AGENTS = "/configuracoes/agentes"
    PORTFOLIO = "/portfolio?aba=oportunidades"

    def self.call(id)
      new(id && Brain::Extensions.code(id)).then { it if id.nil? || it.entries.any? }
    end

    def initialize(code) = @code = code

    def one? = @code.present?
    def entries = @entries ||= Entry.all.select { @code.nil? || it.code == @code }
    def root = @root ||= Brain::Extensions::Drive.root(Entry::DOOR)

    def sync = @sync ||= Sync.new

    # Those with no folder that anyone saw wait for him; the others are on the list. One that ended with its folder in the trash is said there.
    def waiting = entries.reject { it.there? || (it.ended? && it.trashed) }
    def there = entries.select(&:there?)
    def closings = entries.select(&:closing_waits?)
    # Whether a button there changes names at a press: how that goes is said once.
    def renames? = there.any? { it.to_rename || it.to_rename_back }
    def aside = entries.select(&:aside?)
    def in_trash = entries.select(&:trashed)

    # What stops any of them now, said once; what stops one alone is said on its card.
    def trouble = @trouble ||= entries.filter_map { it.making || it.to_close || it.to_reopen || it.new_names || it.to_rename_back }.first&.trouble
    def sending? = Brain::Extensions::Drive.at_work?
    def local(time) = time.in_time_zone(Brain::Extensions.now.time_zone)
  end
end
