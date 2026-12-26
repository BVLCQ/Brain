# The map's export (P6-03e), its kind named by the registry alone, as the page and the command read it.
module MapExportFixtures
  include FakeDocs

  def kind = Brain::Extensions.registry.entries(:export_kind).find { it.extension == "opportunities" }.key
  def map_place(extension) = folder.join("#{Export.file_name(kind, nil)}.#{extension}")

  def turn_on_the_portfolio(*names)
    acting_as(:owner) { (names.presence || %i[ processes opportunities ]).each { extensions(it).turn_on } }
  end

  def export_map(as: :owner, **) = acting_as(as) { Export.write(kind:, **) }
end
