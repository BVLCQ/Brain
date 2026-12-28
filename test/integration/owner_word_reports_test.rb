require "test_helper"

# What the owner decided on a report, and the commands of `reports` that would take it back (OwnerWordMatrix, D-11, P7-02): its comment,
# whether it is there at all, and a reading he undid. What Brain read is no decision of his, though he asked for it (ReportsTest).
class OwnerWordReportsTest < ActionDispatch::IntegrationTest
  include OwnerWordMatrix

  setup do
    turn_on "reports"
    %w[ PROJ-91 PROJ-92 ].each do |code|
      by_agent { write("reports.generate") { ExtensionRecord.generate(type, { "tipo" => "projeto", "projeto" => code }, **PROVENANCE.symbolize_keys) } }
    end
    by_agent { comment("Rascunho", **PROVENANCE.symbolize_keys) }
  end

  holds_his_word({
    "reports.generate" => {
      "a report he took back" => [ -> { ExtensionRecord.find_by!(code: "REL-0002").events.sole.undo }, { tipo: "projeto", projeto: "PROJ-92" } ],
      "a reading he undid" => [ -> { by_agent { made_again }; report.events.last.undo }, { tipo: "projeto", projeto: "PROJ-91" } ]
    },
    "reports.comment" => {
      "a comment he emptied" => [ -> { comment(nil) }, { code: "REL-0001", comentario: "Rascunho" } ],
      "a comment he wrote, emptied" => [ -> { comment("Ficou bom") }, { code: "REL-0001", clear: [ "comentario" ] } ],
      "a comment he replaced" => [ -> { comment("Ficou bom") }, { code: "REL-0001", comentario: "rascunho." } ]
    }
  }, acts: [])

  private
    def made_again
      Project.find_by!(code: "PROJ-91").update_columns(title: "Reforma inteira")
      write("reports.generate") { ExtensionRecord.generate(type, { "tipo" => "projeto", "projeto" => "PROJ-91" }, **PROVENANCE.symbolize_keys) }
    end

    def type = Brain::Extensions.registry.package("reports").types.sole
    def report = ExtensionRecord.find_by!(code: "REL-0001")
    def write(command, &) = Brain::Extensions.run(command, &)
    def comment(text, **provenance) = write("reports.comment") { report.revise({ "comentario" => text }, **provenance) }
end
