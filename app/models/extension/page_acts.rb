# What the extensions that are on offer on a page of the Core's that is of one record, a person or a project (P7-02c, ADR-0030 item 70): the
# command each package names for that page (Declarative::Screens, `pages`), with that record as what it is asked of. The Core draws the
# button and picks its key; the package has no other word, place or part on the page.
class Extension::PageActs
  Act = Data.define(:command, :key, :params)

  # The letters free on both pages, in the order the extensions were turned on; past them a button has none (docs/design/keyboard.md).
  KEYS = %w[ t w y z h m ].freeze

  def self.of(page, subject)
    commands = Extension.turned_on.filter_map { Brain::Extensions.registry.package(it)&.screens&.pages&.dig(page) }
    commands.zip(KEYS).map { |command, key| Act.new(command:, key:, params: command.type.snapshot.asking(page, subject)) }
  end
end
