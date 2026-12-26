# Exportar (J-03, spec/06 §4): one kind, of one record, as Markdown and as the offline page, in the owner's folder. Writing
# there needs no approval, but it is his act: his in person, or an agent's with his words. The command takes no folder, and the
# JSON answer says which one the files are in, for the agent to tell him; a page has it with the map's panel (P6-03e).
class ExportsController < ApplicationController
  command "doors.export", on: :create, kind: :owner_act, scope: :export, ui: false, inverse: "events.undo",
    params: { kind: { type: :string, required: true, max: 40 }, subject: { type: :string, max: 40 }, local: { type: :boolean } },
    example: { kind: "goal", subject: "GOAL-91", local: true }

  def create
    @export = Export.write(**params.expect(export: %i[ kind subject local ]).to_h.symbolize_keys)

    render :create, layout: "command", status: :created
  end
end
