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

  # A package that he read from a repository and did not install yet (P7-06b), saying `words` of itself, or from elsewhere (`held`); answers its token.
  def offer_waits(held: {}, **words)
    facts = { **catalog_has.slice("name", "title", "summary", "version", "category", "digest", "asks", "requires_brain"), "name" => "encomendas_de_fora", "records" => [], "doubts" => [], **words.stringify_keys }
    held = { "place" => { "from" => "git", "url" => "https://git.forno-demo.com/heitor-demo/encomendas" }, "commit" => "ab" * 20, "inside" => "extensao", "texts" => {}, "facts" => facts }.merge(held)
    folder = Brain::Extensions::Declarative.root.then { it.dirname.join("#{it.basename}-offered") }.tap(&:mkpath)
    SecureRandom.hex(16).tap { Update::State.new(folder.join("#{it}.json")).write(held) }
  end
end
