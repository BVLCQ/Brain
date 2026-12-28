# The catalog as if Brain had read it already, with one extension of a stranger's in it (P7-06): for the sweeps, which open every page and
# ask nothing of the network.
module CatalogRead
  def catalog_has(**changes)
    entry = { "name" => "encomendas_demo", "version" => "1.0.0", "sha" => "ab" * 20, "digest" => "sha256:#{"cd" * 32}", "repo" => "https://github.com/padaria-demo/encomendas", "subdir" => "extensao",
      "category" => "operations", "title" => "Encomendas do balcão", "summary" => "Guarda cada encomenda.", "requires_brain" => ">=3.0 <4",
      "asks" => { "reads" => %w[ tasks ], "hosts" => %w[ api.forno-demo.example ], "routines" => %w[ conferir ], "skills" => %w[ encomendas ] } }.merge(changes.stringify_keys)
    Update::State.new(Update.directory.join("extensions-catalog.json")).write("read_at" => Time.current.utc.iso8601, "entries" => [ entry ])
    entry
  end
end
