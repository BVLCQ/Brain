# How a read went (G-03, spec/07 §7, `brain_sources.report`; Brain 2's `snapshot --empty` and `--fail`): the agent says,
# for a source it read, that it brought news, that the window had nothing new, or that the read failed and why. Any
# presence reports, Auto-sync above all; a report changes only the source's read history, never what is read or how.
# Two failures in a row put the source on Saúde.
class Sources::ReportsController < ApplicationController
  include JsonOnly

  command "sources.report", on: :create, kind: :fact, owner_word: "records what a read saw: which sources are read is his, and one he took off takes no report", irreversible: true, ui: false,
    params: {
      # The source's key, as `inbox.snapshot_save` takes it; not `key`, which the CLI refuses as a secret's flag.
      source_key: { type: :string, required: true, max: 64 },
      kind: { type: :string, max: 40 },
      outcome: { type: :string, required: true, enum: Source::OUTCOMES },
      error: { type: :string, max: 2_000 }
    }.merge(Brain::Commands::Declaration::PROVENANCE),
    example: { source_key: "slack-forno-e-farinha", outcome: "sem_novidade" }

  def create
    @source = Source.for_key(params[:source_key], kind: params[:kind]) or
      raise Brain::Error::NotFound, t("sources.refusals.unlisted", action: "source_read", key: params[:source_key].truncate(64))

    @source.report(outcome: params[:outcome], error: params[:error], prov: params[:prov].presence || "observado",
      source: params[:source].presence || @source.key)
  end
end
