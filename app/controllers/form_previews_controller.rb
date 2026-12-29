# What a typed date or duration means, as the server reads it (E-15, L-06): the live note beside the field of a form, and
# the same reading an agent can ask for before it writes. A text it cannot read is an answer here, not a refusal: the
# preview says why, and only the save refuses.
class FormPreviewsController < ApplicationController
  command "forms.preview", on: :show, kind: :read, phone: true, ui: false,
    params: { kind: { type: :string, required: true, enum: Form::Preview::KINDS }, text: { type: :string, max: 1_000 } },
    example: { kind: "due", text: "sex" }

  def show
    @preview = Form::Preview.read(params[:kind], params[:text])

    respond_to { |format| format.json }
  end
end
