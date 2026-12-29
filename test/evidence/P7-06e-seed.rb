# What P7-06e's scenarios start from, in a development checkout with the bakery's demo: two packages installed from a folder and on, one of which
# needs the other, and two records in it. Run it with the server stopped, by `bin/rails runner`.
abort "only in development" unless Rails.env.development?

FOLDER = Pathname("/tmp/forno-demo")

def write_package(name, files)
  FileUtils.rm_rf(FOLDER.join(name))
  files.each { |path, text| FOLDER.join(name, path).tap { it.dirname.mkpath }.write(text.is_a?(Hash) ? text.to_yaml : text) }
end

fields = { "produto" => { "type" => "text", "required" => true, "max" => 80 }, "sobrou" => { "type" => "integer", "min" => 0, "max" => 500 }, "recado" => { "type" => "text" } }
write_package "vitrine_demo",
  "extension.yml" => { "name" => "vitrine_demo", "version" => "1.0.0", "requires_brain" => ">=3.0 <4", "title" => "Vitrine do balcão", "summary" => "Anota o que ficou na vitrine no fim do dia.",
    "category" => "operations", "reads" => %w[ tasks ], "declarative" => { "skills" => %w[ vitrinedemo ], "records" => %w[ sobra ], "commands" => %w[ create doar ] } },
  "records.yml" => { "sobra" => { "prefix" => "SOB", "schema_version" => 1, "title" => "produto", "fields" => fields, "states" => %w[ guardada doada ], "moves" => { "doar" => { "from" => %w[ guardada ], "to" => "doada" } } } },
  "commands.yml" => { "create" => { "act" => "create", "record" => "sobra" }, "doar" => { "act" => "move", "record" => "sobra", "move" => "doar" } },
  "locales/pt-BR.yml" => { "vitrine_demo" => { "records" => { "sobra" => { "name" => "Sobra", "fields" => { "produto" => "Produto", "sobrou" => "Sobrou", "recado" => "Recado" },
    "states" => { "guardada" => "Guardada", "doada" => "Doada" }, "moves" => { "doar" => "Doar" } } } } },
  "mcp/prompts/vitrinedemo.md" => "---\nname: vitrinedemo\ndescription: Confere o que sobrou na vitrine\n---\n\nLeia o que sobrou na vitrine e diga o que repetir amanhã.\n"
write_package "doacoes_demo", "extension.yml" => { "name" => "doacoes_demo", "version" => "1.0.0", "requires_brain" => ">=3.0 <4", "title" => "Doações da semana",
  "summary" => "Lembra o que da vitrine vai para doação.", "category" => "operations", "requires" => { "vitrine_demo" => ">=1.0" }, "declarative" => {} }

# The files of a run before: `demo:reset` forgets that export, and one Brain does not know is never written over.
%w[ html md ].each { Export::Folder.default.path.join("brain-records-vitrine_demo.#{it}").delete if Export::Folder.default.path.join("brain-records-vitrine_demo.#{it}").file? }

Current.set(presence: "owner", via: "ui") do
  %w[ vitrine_demo doacoes_demo ].each do |name|
    offer = Extension::Offer.take(FOLDER.join(name).to_s)
    offer.installation(shown: offer.shown, takes_records: true).call
    activation = Extension::Activation.new(name)
    Extension.turn_on(name, reads: activation.reads, skills: activation.skills.map(&:token))
  end
  type = Brain::Extensions.registry.packages.fetch("vitrine_demo").types.first
  [ { "produto" => "Pão de queijo", "sobrou" => 6, "recado" => "=SOMA(A1:A3)\nFornada das 16h" }, { "produto" => "Sonho", "sobrou" => 2 } ].each do |values|
    Brain::Extensions.run("vitrine_demo.create") { ExtensionRecord.add(type, values) }
  end
end
puts "vitrine_demo and doacoes_demo are on, with #{ExtensionRecord.where(extension: "vitrine_demo").count} records; exports go to #{Export::Folder.default.path}"
