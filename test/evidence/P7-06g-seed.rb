# What P7-06g's scenarios start from, in a development checkout with the bakery's demo: two packages installed from a folder, on and with records, and
# the next version of each written there. The one of `fornadas_demo` has a type and a field no more, and another only on the list, which cuts it. `balcao_demo` has a file of somebody's beside its own, so
# the start leaves it out and nobody can say what its next version changes. Run it with the server stopped, by `bin/rails runner`.
abort "only in development" unless Rails.env.development?

FOLDER = Pathname("/tmp/forno-demo")

def write_package(name, version:, title:, summary:, records:, words:, screens: {})
  FileUtils.rm_rf(FOLDER.join(name))
  { "extension.yml" => { "name" => name, "version" => version, "requires_brain" => ">=3.0 <4", "title" => title, "summary" => summary, "category" => "operations",
      "declarative" => { "records" => records.keys, "commands" => records.keys.map { "criar_#{it}" }, "screens" => screens.keys }.compact_blank },
    "records.yml" => records.to_h { |type, (prefix, fields)| [ type, { "prefix" => prefix, "schema_version" => 1, "title" => fields.keys.first, "fields" => fields.transform_values(&:dup) } ] },
    "commands.yml" => records.keys.to_h { [ "criar_#{it}", { "act" => "create", "record" => it } ] },
    "screens.yml" => screens.presence,
    "locales/pt-BR.yml" => { name => { "records" => records.to_h { |type, (_, fields)| [ type, { "name" => words.fetch(type), "fields" => words.slice(*fields.keys) } ] } } } }.compact.each do |path, content|
    FOLDER.join(name, path).tap { it.dirname.mkpath }.write(content.to_yaml)
  end
end

def install(name, records)
  offer = Extension::Offer.take(FOLDER.join(name).to_s)
  offer.installation(shown: offer.shown, takes_records: true).call
  Extension.turn_on(name)
  records.each do |type, values|
    Brain::Extensions.run("#{name}.criar_#{type}") { ExtensionRecord.add(Brain::Extensions.registry.packages.fetch(name).types.find { it.name == type }, values) }
  end
end

name, text, number = { "type" => "text", "required" => true, "max" => 80 }, { "type" => "text" }, { "type" => "integer", "min" => 0, "max" => 500 }
words = { "fornada" => "Fornada", "sobra" => "Sobra", "pao" => "Pão", "quantos" => "Quantos", "recado" => "Recado", "saiu" => "Como saiu", "produto" => "Produto", "sobrou" => "Sobrou", "reserva" => "Reserva", "cliente" => "Cliente" }
page = ->(detail) { { "list" => { "record" => "fornada", "texts" => [ "saiu" ] }, "detail" => detail } }
baking = { title: "Caderno de fornadas", summary: "Anota o que saiu do forno e o que sobrou.", words: }
counter = { title: "Encomendas do balcão", summary: "Anota o que pediram no balcão.", words: }

# What a run before left: `demo:reset` forgets the extensions and the export, and leaves their files, which Brain would not write over.
%w[ fornadas_demo balcao_demo ].each do |left|
  FileUtils.rm_rf(Brain::Extensions::Declarative.root.join(left))
  Brain::Extensions.registry.forget(left)
end
Export::Folder.default.path.glob("brain-records-{fornadas,balcao}_demo.{html,md}").each(&:delete)

Current.set(presence: "owner", via: "ui") do
  write_package "fornadas_demo", version: "1.0.0", records: { "fornada" => [ "FOR", { "pao" => name, "quantos" => number, "recado" => text, "saiu" => text } ], "sobra" => [ "SOB", { "produto" => name, "sobrou" => number } ] }, screens: page.({}), **baking
  install "fornadas_demo", [ [ "fornada", { "pao" => "Pão francês", "quantos" => 120, "recado" => "Forno 2 esquentou demais", "saiu" => "Dourou por igual, com a casca fina. As da prateleira de cima passaram do ponto, e as de baixo pediram mais dois minutos de forno." } ], [ "fornada", { "pao" => "Broa de milho", "quantos" => 40 } ],
    [ "sobra", { "produto" => "Pão de queijo", "sobrou" => 6 } ], [ "sobra", { "produto" => "Sonho", "sobrou" => 2 } ] ]
  write_package "balcao_demo", version: "1.0.0", records: { "reserva" => [ "RES", { "cliente" => name, "recado" => text } ] }, **counter
  install "balcao_demo", [ [ "reserva", { "cliente" => "Pousada da serra", "recado" => "Entregar antes das 7h" } ] ]
end
Brain::Extensions::Declarative.root.join("balcao_demo/anotacoes.txt").write("ligar para o contador")

write_package "fornadas_demo", version: "2.0.0", records: { "fornada" => [ "FOR", { "pao" => name, "quantos" => number, "saiu" => text } ] }, screens: page.({ "fields" => %w[ pao quantos ] }), **baking
write_package "balcao_demo", version: "2.0.0", records: { "reserva" => [ "RES", { "cliente" => name } ] }, **counter
puts "fornadas_demo and balcao_demo 1.0.0 are installed, and 2.0.0 of each is in #{FOLDER}; exports go to #{Export::Folder.default.path}"
