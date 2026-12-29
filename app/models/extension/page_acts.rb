# What the extensions that are on offer on a page of the Core's that is of one record, a person or a project (P7-02c, ADR-0030 item 70): the
# command each package names for that page (Declarative::Screens, `pages`), with that record as what it is asked of. The Core draws the
# button and picks its key; the package has no other word, place or part on the page.
class Extension::PageActs
  Act = Data.define(:command, :key, :params)

  # The letters free on both pages, in the order the extensions were turned on; past them a button has none (docs/design/keyboard.md).
  KEYS = %w[ t w y z h m ].freeze

  def self.of(page, subject)
    commands = Extension.turned_on.filter_map { Brain::Extensions.registry.package(it)&.pages&.dig(page) }
    commands.zip(KEYS).map { |command, key| Act.new(command:, key:, params: command.type.snapshot.asking(page, subject)) }
  end

  # The address of the page whose button asks `command` of just this, worked out from who or what it asks of; nil when no page has one that
  # does, or there is nobody and nothing by that name.
  def self.address_of(command, given)
    pages = Brain::Extensions.registry.package(command.type.extension).pages.select { |_, named| named == command }.keys
    pages.filter_map { |page| subject_of(page, command, given)&.then { address(page, it) } }.first
  end

  def self.subject_of(page, command, given)
    subject = given[command.type.snapshot.asking(page, nil).keys.last]
    subject if subject.is_a?(String) && given.to_a.to_set.superset?(command.type.snapshot.asking(page, subject).to_a.to_set)
  end

  def self.address(page, subject)
    if page == "person"
      Person.find_by(slug: subject)&.then { Rails.application.routes.url_helpers.person_path(it) }
    else
      Project.find_by(code: subject)&.then { Nav.record_path(it.code) }
    end
  end
  private_class_method :subject_of, :address
end
