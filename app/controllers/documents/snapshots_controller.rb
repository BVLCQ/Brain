# Snapshot before use (G-02, spec/07 §1, `brain_inbox.snapshot_save`; Brain 2's `snapshot`): what the agent read from a
# source is stored as an original under the source's stable key before anything is drawn from it. A pull whose content
# is the key's last pull is silence: nothing is written or recorded, and the answer says so. The same bytes under another
# key find the original that has them. A failed pull is not a snapshot: it is reported on Fontes (`brain_sources.report`).
#
# The key is `source_key`: the CLI refuses `--key` as a secret's flag (spec/03 §4). An agent, Auto-sync included, saves
# snapshots: storing what was read is the point of the unattended run.
class Documents::SnapshotsController < ApplicationController
  include JsonOnly

  # Brain 2 had no cap on a snapshot; a busy Slack channel's week runs to a few hundred thousand characters.
  CONTENT_LIMIT = 5_000_000

  command "inbox.snapshot_save", on: :create, kind: :fact, owner_word: "the same content finds the original as he left it, discarded included; another content is another original", inverse: "events.undo", ui: false,
    params: {
      source_key: { type: :string, required: true, max: 200 },
      content: { type: :string, required: true, max: CONTENT_LIMIT },
      prefix: { type: :string, max: 100 },
      ext: { type: :string, max: 21 },
      kind: { type: :string, enum: Original::Classifiable::KINDS },
      captured_at: { type: :string, code: true, max: 40 }
    }.merge(Brain::Commands::Declaration::PROVENANCE),
    example: { source_key: "slack-forno-e-farinha", prefix: "slack",
      content: "_pull: 2026-12-18T07:00\nheitor-demo: o forno novo chega na sexta; marina-demo confirma a fornada de teste." }

  def create
    key = params[:source_key]
    last_pull = Original.where(key:).order(:id).last
    @original = Original.snapshot(key:, content: params[:content], prefix: params[:prefix].presence, ext: params[:ext].presence || "md",
      kind: params[:kind].presence, captured_at:, prov: params[:prov].presence || "doc", source: params[:source].presence || key)
    @outcome = outcome(last_pull)

    render :create, layout: "command", status: @outcome == :saved ? :created : :ok
  end

  private
    # When the pull happened, as the agent says it (ISO 8601; without an offset, in the machine's zone), or now.
    def captured_at
      if params[:captured_at].present?
        Current.zone.iso8601(params[:captured_at])
      end
    rescue ArgumentError
      raise Brain::Error::Usage.new(t("documents.pipeline.snapshot.captured_at_invalid", value: params[:captured_at].truncate(40)), field: "captured_at")
    end

    # A new original, the key's last pull again, or bytes an original already has (another key's, or an older pull's).
    def outcome(last_pull)
      if @original.previously_new_record?
        :saved
      elsif @original == last_pull
        :unchanged
      else
        :known
      end
    end
end
