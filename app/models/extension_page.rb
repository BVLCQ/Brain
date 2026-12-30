# A page an extension registers (spec/11 §3, P2-12), at the address the owner opened: the page itself at its path, or
# one of its records at `<path>/<code>` (spec/04 §4). The routes ask it, as a constraint after every Core route, against
# the registry in memory, so routing never queries and the owner guard runs first (#221). Whether the extension is on
# is the controller's question, after the guard: a turned-off extension's pages are no page (spec/04 §4), and they and
# its records' exact codes say that its area is off, with Ligar (O-05).
class ExtensionPage
  attr_reader :entry, :id

  # The registered page at `path`, on or off, or nil. A page may sit under another one's address (Portfólio's Processos,
  # `/portfolio/processos`, under `/portfolio`), so the longest root that holds the path wins, whatever order the
  # extensions registered in: its own address before a record of the shorter one.
  def self.find(path)
    Brain::Extensions.registry.entries(:page).sort_by { -it.attributes[:path].size }.each do |entry|
      root = entry.attributes[:path]

      if path == root
        return new(entry, nil)
      elsif path.start_with?("#{root}/") && (id = path.delete_prefix("#{root}/")).exclude?("/")
        return new(entry, id)
      end
    end

    nil
  end

  # Where a record of an extension lives (spec/11 §3): `<its page>/<code>`, on its first page; nil when it has none. `on` is the extension whose
  # page about it is asked for: one whose own is about the records of those it requires.
  def self.record_path(code, on: nil)
    type = (sequence, = Codes.split(code)) && Brain::Extensions.registry.record_type_with_prefix(sequence)
    if type && on && (page = Brain::Extensions.registry.entries(:page).find { it.extension == on }) && new(page, nil).record_types.include?(type)
      return "#{page.attributes[:path]}/#{code}"
    end

    page = type && Brain::Extensions.registry.entries(:page).find { it.extension == type.extension }
    "#{page.attributes[:path]}/#{code}" if page
  end

  def self.matches?(request)
    find(request.path).present?
  end

  def initialize(entry, id)
    @entry, @id = entry, id
  end

  def extension
    entry.extension
  end

  def on?
    Brain::Extensions.on?(extension)
  end

  # Whether one of the records its pages are about has the code the address names, read from its table by name without
  # running the extension, so the page can say so while it is off.
  def holds?(code)
    (code = Codes.parse(code)).present? && among([ code ]).any?
  end

  # Those of the codes that are of its records.
  def among(codes) = record_types.select { shows?(it) }.flat_map { Extension::RecordTable.new(it).among(codes) }

  # Whether a record of the type has its page here: the page of a package is of one type, whatever others it brings (P7-01f).
  def shows?(record_type)
    screens = Brain::Extensions.registry.package(extension)&.screens
    screens.nil? || screens.type.name == record_type.key
  end

  # How many records the extension keeps, which wait for it while it is off (R14), counted the same way.
  def stored
    Extension::RecordTable.of(extension).sum(&:count)
  end

  def path = [ entry.attributes[:path], id ].compact.join("/")

  def title
    entry.attributes[:title]
  end

  def template
    entry.attributes[:template]
  end

  # What the extension's `with` answers for the record's code, or for nil on the page itself; nil when a record's code
  # names nothing, or when the page has no records. A package has no class: its
  # page is answered by its Screens, which also reads what else the address asks for (`asked`).
  def model(asked = {})
    if (with = entry.attributes[:with])
      with.is_a?(String) ? Brain::Extensions.asking(extension) { with.constantize.call(id) } : with.call(id, asked)
    end
  end

  def record_types = self.class.record_types_of(extension)

  # The extension's own; for one that keeps none, those of the extensions it requires, whose records its page, and what it puts in Revisão, are about (P6-06a).
  def self.record_types_of(extension)
    types = Brain::Extensions.registry.entries(:record_type)
    required = Brain::Extensions.registry.manifest(extension)&.requires.to_h.keys

    types.select { it.extension == extension }.presence || types.select { it.extension.in?(required) }
  end
end
