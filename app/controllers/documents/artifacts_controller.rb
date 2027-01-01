# The agent's extraction of an original (spec/07 §2 step 5, `brain_inbox.artifact_write`; Brain 2's `artifact` and `add`):
# its kind, title and summary, the people and plan nodes it concerns and the deliverable it supports, the text the agent
# transcribed when the original is audio or video (G-11, N-11), and the facts it yielded (tasks, decisions, wins…, each
# one a command of the catalog, Brain::Commands::Facts), written in one call and one transaction: a refusal of any part
# (an unknown person, a plan node the plan does not have, a second artifact, a text that would replace another, a fact its
# own command refuses) leaves nothing written. One artifact per original; marking the original processed is
# `inbox.archive`.
class Documents::ArtifactsController < ApplicationController
  include JsonOnly

  command "inbox.artifact_write", on: :create, kind: :fact, owner_word: :guarded, inverse: "events.undo", ui: false,
    params: {
      kind: { type: :string, required: true, enum: Artifact::KINDS + Artifact::KIND_SPELLINGS.keys },
      title: { type: :string, required: true, max: 300 },
      summary: { type: :string, max: 100_000 },
      people: { type: :strings, max_items: 50, max: 200 },
      projects: { type: :strings, code: true, max_items: 20, max: 100 },
      deliverable: { type: :string, code: true, max: 100 },
      occurred_on: { type: :date },
      text: { type: :string, max: Original::Transcribable::TEXT_LIMIT },
      facts: Brain::Commands::Facts::PARAM
    }.merge(Brain::Commands::Declaration::PROVENANCE),
    example: { kind: "conector", title: "Slack: a massa madre está pronta", summary: "heitor-demo avisou que a massa madre fica pronta para amanhã.",
      people: [ "heitor-demo" ], projects: [ "PROJ-92" ],
      facts: [ { command: "actions.open", params: { title: "Conferir a massa madre amanhã cedo", list: "watching" } } ] }

  def create
    @original = Original.find_by!(code: Codes.parse(params[:document_id]))

    @artifact = @original.write_artifact(kind: params[:kind], title: params[:title], summary: params[:summary].presence,
      people: Array(params[:people]), projects: Array(params[:projects]), deliverable: params[:deliverable].presence,
      occurred_on: params[:occurred_on].presence&.to_date, text: params[:text], prov: params[:prov].presence, source: params[:source].presence) do |artifact|
      @facts = Brain::Commands::Facts.new(@checked_params["facts"], source: @original.code, prov: params[:prov].presence, on: artifact.occurred_on).record
    end

    render :create, layout: "command", status: :created
  end
end
