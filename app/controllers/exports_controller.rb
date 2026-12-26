# Exportar (J-03, spec/06 §4): one kind, of one record, as Markdown and as the offline page, in the owner's folder. Writing
# there needs no approval, but it is his act: his in person, or an agent's with his words. The command takes no folder, and the
# JSON answer says which one the files are in, for the agent to tell him; a page has it with the map's panel (P6-03e).
# `drive` asks for the Drive folder of its link as well, which writes nothing there: the export waits in Revisão for his yes
# (Exports::SendingsController).
#
# Its page (spec/04 §4) says where it is, what waits for him with the exact text, and what became of the last send. An agent
# reads there the payload it shows him, and the `digest` it sends back with his words.
class ExportsController < ApplicationController
  command "doors.export", on: :create, kind: :owner_act, scope: :export, ui: false, inverse: "events.undo",
    params: { kind: { type: :string, required: true, max: 40 }, subject: { type: :string, max: 40 }, local: { type: :boolean }, drive: { type: :string, max: 500 } },
    example: { kind: "goal", subject: "GOAL-91", local: true }
  command "doors.export_show", on: :show, kind: :read, ui: true, example: {}

  def create
    @export = Export.write(**params.expect(export: %i[ kind subject local drive ]).to_h.symbolize_keys)

    render :create, layout: "command", status: :created
  end

  def show
    @export = Export.find_by!(code: Codes.parse(params[:id]))
    @drive = @export.drive
    @run = @drive.last_run

    respond_to do |format|
      format.html { @events = @export.events.order(:id).to_a }
      format.json { render :show, layout: "command" }
    end
  end
end
