# Privacidade (H-06): each place Brain may send something to (Configurations::Privacy), what memory sends out as set, and the egress register, the newest calls first; and, while a native
# local extension's code runs in Brain, that the guarantees are suspended (N-06). The register's read face is here too
# (P6-01c, reading 17): `settings.egress` answers it JSON-only for the CLI and the MCP, F-03's grouped read, with no
# control on the page — the owner's face is this page and Conexões › Google.
class Configurations::PrivacyController < Configurations::BaseController
  # The register's rows a read answers: the 100 newest, never the register whole (a register of thousands of rows
  # stays a bounded answer on the page, the CLI and the MCP alike).
  LIMIT = 100

  command "settings.egress", on: :index, kind: :read, ui: false, example: {}

  def index
    @entries = recent

    respond_to do |format|
      format.json { render :index, layout: "command" }
    end
  end

  def show
    @leaving = MemorySetup.current.leaving
    @server_here = Memory::ServerSetup.new.here?
    @entries = recent
    @page = Configurations::Privacy.new
    @running = Extension::Natives.running
  end

  private
    # The register's rows, the newest first (two of one second keep their id's order), with the agent and the approval
    # each door run names read at once: the page and the JSON face render a hundred rows, never a hundred look-ups.
    def recent
      EgressEntry.includes(:harness, :approval).order(created_at: :desc, id: :desc).limit(LIMIT).to_a
    end
end
