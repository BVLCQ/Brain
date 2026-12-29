require "support/package_fixtures"

# A package of the bakery's whose records are readings of Brain's (P7-02, ADR-0030 item 36), as a stranger may write one: `fichas_demo`,
# with one option for each way a reading is asked. It is any package, and never the one that ships (`reports`).
module ReadingPackage
  extend ActiveSupport::Concern
  include PackageFixtures

  RECORDS = { "ficha" => { "prefix" => "FIC", "schema_version" => 1, "title" => "nome", "fields" => {
    "nome" => { "type" => "text", "required" => true }, "feito_em" => { "type" => "date" }, "de" => { "type" => "choice", "required" => true, "options" => %w[ semana obra gente tudo ] },
    "dia" => { "type" => "date" }, "obra" => { "type" => "link", "to" => "PROJ" }, "quem" => { "type" => "person" }, "nota" => { "type" => "text" } },
    "snapshot" => { "by" => "de", "day" => "feito_em", "of" => { "semana" => { "read" => "week", "from" => "dia" }, "obra" => { "read" => "project", "from" => "obra" },
      "gente" => { "read" => "person", "from" => "quem" }, "tudo" => { "read" => "overview" } } } } }.freeze
  # The same type before it was a reading: its title is somebody's.
  TYPED = { "ficha" => RECORDS["ficha"].except("snapshot") }.freeze
  # The same with one option more, a period, which is asked with two fields, and with the agent's text on the week's.
  PERIOD = { "ficha" => RECORDS["ficha"].deep_merge("fields" => { "de" => { "options" => %w[ semana obra gente tudo tempo ] }, "inicio" => { "type" => "date" }, "fim" => { "type" => "date" } },
    "snapshot" => { "of" => { "tempo" => { "read" => "period", "from" => "inicio", "to" => "fim" }, "semana" => { "text" => true } } }) }.freeze
  COMMANDS = { "gerar" => { "act" => "generate", "record" => "ficha" }, "anotar" => { "act" => "revise", "record" => "ficha" } }.freeze
  READS = %w[ planning.read tasks.read people.read decisions.read wins.read ].freeze
  SCREENS = { "list" => { "record" => "ficha" }, "detail" => {}, "form" => { "create" => "gerar" } }.freeze

  private
    def write_reading(name = "fichas_demo", records: RECORDS, commands: COMMANDS, reads: READS, declarative: {}, manifest: {}, **parts)
      dir = write_records(name, records:, commands:, manifest: { "reads" => reads, **manifest }, **parts)
      written = YAML.safe_load(dir.join("extension.yml").read)
      dir.join("extension.yml").write(written.merge("declarative" => written["declarative"].merge(declarative)).to_yaml)
      dir
    end
end
