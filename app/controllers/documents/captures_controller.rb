# The drop zone's copy (E-16, P3-12): the owner brings files or folders from this machine, and each file stays where
# it is. The move is `inbox.move`'s, on its own controller, behind the confirm gate. An agent never points Brain at
# paths by itself: the drop is the owner's, in person or relayed with his words.
class Documents::CapturesController < ApplicationController
  include DropAnswers

  command "inbox.capture", on: :create, kind: :owner_act, inverse: "events.undo", ui: true, params: DropAnswers::PARAMS,
    scope: :document, example: { paths: [ "/Users/voce/Documentos/contrato-da-reforma.pdf" ] }

  def create
    @drop = Original.drop(paths:, **provenance)
    answer_drop @drop.captured.any? ? t("documents.drop.captured", count: @drop.captured.size) : nothing_brought
  end
end
