# What P7-06c's scenarios start from, in a development checkout with the bakery's demo: a package installed from a folder, on, with two records, and
# its next version, which lets agents do what only the owner did, written in that folder. Run it with the server stopped, by `bin/rails runner`.
abort "only in development" unless Rails.env.development?

FOLDER = Pathname("/tmp/forno-demo/vitrine_demo")

def write_package(version:, reads:, fields:, gate:, body:)
  FileUtils.rm_rf(FOLDER)
  labels = { "produto" => "Produto", "sobrou" => "Sobrou", "recado" => "Recado" }
  { "extension.yml" => { "name" => "vitrine_demo", "version" => version, "requires_brain" => ">=3.0 <4", "title" => "Vitrine do balcão", "summary" => "Anota o que ficou na vitrine no fim do dia.",
      "category" => "operations", "reads" => reads, "declarative" => { "skills" => %w[ vitrinedemo ], "records" => %w[ sobra ], "commands" => %w[ create revise doar ] } }.to_yaml,
    "records.yml" => { "sobra" => { "prefix" => "SOB", "schema_version" => 1, "title" => "produto", "fields" => fields, "states" => %w[ guardada doada ], "moves" => { "doar" => { "from" => %w[ guardada ], "to" => "doada", **gate } } } }.to_yaml,
    "commands.yml" => { **%w[ create revise ].to_h { [ it, { "act" => it, "record" => "sobra" } ] }, "doar" => { "act" => "move", "record" => "sobra", "move" => "doar" } }.to_yaml,
    "locales/pt-BR.yml" => { "vitrine_demo" => { "records" => { "sobra" => { "name" => "Sobra", "fields" => labels.slice(*fields.keys), "states" => { "guardada" => "Guardada", "doada" => "Doada" }, "moves" => { "doar" => "Doar" } } } } }.to_yaml,
    "mcp/prompts/vitrinedemo.md" => "---\nname: vitrinedemo\ndescription: Confere o que sobrou na vitrine\n---\n\n#{body}\n" }.each do |path, text|
    FOLDER.join(path).tap { it.dirname.mkpath }.write(text)
  end
end

text, number = { "type" => "text", "required" => true, "max" => 80 }, { "type" => "integer", "min" => 0, "max" => 500 }
write_package version: "1.0.0", reads: %w[ tasks people ], fields: { "produto" => text, "sobrou" => number, "recado" => { "type" => "text" } }, gate: { "gate" => "owner" }, body: "Leia o que sobrou na vitrine e diga o que repetir amanhã."

Current.set(presence: "owner", via: "ui") do
  offer = Extension::Offer.take(FOLDER.to_s)
  offer.installation(shown: offer.shown).call
  activation = Extension::Activation.new("vitrine_demo")
  Extension.turn_on("vitrine_demo", reads: activation.reads, skills: activation.skills.map(&:token))
  type = Brain::Extensions.registry.packages.fetch("vitrine_demo").types.first
  [ { "produto" => "Pão de queijo", "sobrou" => 6, "recado" => "Fornada das 16h" }, { "produto" => "Sonho", "sobrou" => 2 } ].each do |values|
    Brain::Extensions.run("vitrine_demo.create") { ExtensionRecord.add(type, values) }
  end
end

write_package version: "1.1.0", reads: %w[ tasks transcripts ], fields: { "produto" => text, "sobrou" => number.merge("required" => true) }, gate: {}, body: "Leia o que sobrou na vitrine e o que se falou dela, e diga o que repetir amanhã."
puts "vitrine_demo 1.0.0 is on, and 1.1.0 is in #{FOLDER}"
