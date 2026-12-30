# Exportar (J-03, spec/06 §4): one kind, of one record, as Markdown and as the offline page, in the owner's folder. Writing
# there needs no approval, but it is his act: his in person, or an agent's with his words. The command takes no folder, and the
# JSON answer says which one the files are in, for the agent to tell him. The page is the panel of what is exported
# (exports/_panel), and he goes back to it with a toast.
# `drive` asks for the Drive folder of its link as well, which writes nothing there: the export waits in Revisão for his yes
# (Exports::SendingsController).
#
# Its page (spec/04 §4) says where it is, what waits for him with the exact text, and what became of the last send. An agent
# reads there the payload it shows him, and the `digest` it sends back with his words.
class ExportsController < ApplicationController
  include ReviewWrites

  command "doors.export", on: :create, kind: :owner_act, scope: :export, ui: true, inverse: "events.undo",
    params: { kind: { type: :string, required: true, max: 81 }, subject: { type: :string, code: true, max: 40 }, local: { type: :boolean }, drive: { type: :string, max: 500 } },
    example: { kind: "goal", subject: "GOAL-91", local: true }
  command "doors.export_show", on: :show, kind: :read, ui: true, example: {}

  def create
    @export = Export.write(**params.expect(export: %i[ kind subject local drive ]).to_h.symbolize_keys)

    respond_to do |format|
      format.html { redirect_to back_where_he_acted, status: :see_other, notice: said_on_page }
      format.json { render :create, layout: "command", status: :created }
    end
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

  private
    def said_on_page
      "#{t(".on_page", code: @export.code, kind: @export.kind_title)} #{@export.drive.told("exports.create.drive")}".strip
    end

    # A link that is no folder's stays in the panel's field, for him to put right (exports/_panel).
    def refuse_on_page(error)
      flash[:export_link] = params.dig(:export, :drive) if request.format.html? && error.is_a?(Export::Refused) && error.reason == :drive_link
      super
    end
end
