# Enviar and Não enviar (P6-03d, spec/06 §2 and §4): an export he asked to send to Drive, item by item. Enviar is a door: its
# dialog shows the very text that would leave, where it goes and what he has to know first, and only his yes to that starts the
# run (Export::Drive#approve). An agent that relays him sends back the `digest` of what it showed him, since a yes to an older
# text is no yes to this one. Não enviar is his act, with its undo.
class Exports::SendingsController < ApplicationController
  include ReviewWrites

  command "doors.export_send", on: :create, kind: :door, gate: :exact_payload, ui: true,
    irreversible: true,
    params: { digest: { type: :string, code: true, max: 64 } }.merge(Brain::Commands::Declaration::PROVENANCE), example: {}
  command "doors.export_drop", on: :destroy, kind: :owner_act, inverse: "events.undo", ui: true,
    params: Brain::Commands::Declaration::PROVENANCE, example: {}

  before_action { @export = Export.find_by!(code: Codes.parse(params[:export_id])) }

  def create
    run = @export.drive.approve(digest: params[:digest], **provenance)
    respond_with_review t("exports.drive.approved", code: @export.code), { code: @export.code, run: run.id }
  end

  def destroy
    @export.drop_drive(**provenance)
    respond_with_review t("exports.drive.dropped", code: @export.code), { code: @export.code }
  end

  private
    # What would leave, or why nothing can: said before any dialog opens.
    def gate_payload
      trouble = @export.drive.trouble
      raise Brain::Error::Validation.new(trouble, field: "drive") if trouble

      @export.drive.shown
    end

    def gate_destination = @export.drive.destination

    def gate_warning = @export.drive.warnings.presence&.then { Gate::Line.join(it, " ") }
end
