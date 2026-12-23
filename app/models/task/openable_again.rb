# A task the owner dropped, asked for again by an agent alone or an unattended run (D-11, #70). The same title, however it is
# written, or the same source is his "no" again: nothing is opened, and it is put to him as a proposal about the dropped task.
# His yes to that proposal is a new word, and the same call then opens it. One that is only alike is opened, and the answer
# names what he had dropped (`dropped_alike`).
#
# The same source is the same original, or the same link. Another pull of a channel is another source, or one task dropped
# would silence the whole channel; and words like "conversa de 14/12" name nothing Brain can tell apart.
module Task::OpenableAgain
  extend ActiveSupport::Concern

  DROPS = %w[ task_dropped v2_action_dropped ].freeze
  LINK = %r{\Ahttps?://}i
  ALIKE_LIMIT = 3

  class_methods do
    # The task, or the proposal that asks the owner for it. Anybody he speaks through opens at once.
    def open_or_propose(title:, source: nil, prov: nil, occurred_on: nil, **given)
      if (dropped = dropped_by_owner(title:, source:))
        Proposal.ask(kind: "outro", target: dropped.code, summary: dropped.again_as(title), evidence: (I18n.t("tasks.again.evidence", source:) if source),
          prov:, source:, occurred_on:).first
      else
        open(title:, source:, prov:, occurred_on:, **given)
      end
    end

    # What the owner dropped that this would bring back, the latest first, or nil.
    def dropped_by_owner(title:, source: nil)
      return unless Current.agent_voice?

      original = Original.find_by(code: Codes.parse(source))&.code
      place = original || source.to_s[LINK] && source
      where(status: "descartada").order(id: :desc).find do |task|
        same = Folding.same_words?(task.title, title) || (place && [ task.source, Codes.parse(task.source) ].include?(place))
        same && task.dropped_for_good?(title)
      end
    end

    private
      def refuse_dropped_again(title, source)
        if (dropped = dropped_by_owner(title:, source:))
          Autonomy::Policy.refuse_over_owner(I18n.t("tasks.refusals.dropped_by_owner", action: "task_opened", code: dropped.code), review_code: dropped.code)
        end
      end
  end

  # Whether dropping it is his last word on opening one with this title.
  def dropped_for_good?(title)
    his = events.where(action: DROPS).order(:id).last
    his&.by_owner? && Proposal.where(kind: "outro", target: self, status: "aceita").none? do |proposal|
      Folding.same_words?(proposal.summary, again_as(title)) && proposal.owner_events("proposal_accepted").any? { it.id > his.id }
    end
  end

  def again_as(title)
    I18n.t("tasks.again.summary", code:, title:)
  end

  # What an agent is told beside the task it opened: those the owner dropped that are like it, the closest first.
  def dropped_alike
    return [] unless Current.agent_voice?

    self.class.similar(similarity_profile, among: Task.where(status: "descartada"), limit: nil)
      .select { |alike| Task.find_by!(code: alike[:code]).events.where(action: DROPS).order(:id).last&.by_owner? }.first(ALIKE_LIMIT)
      .map { |alike| I18n.t("tasks.warnings.dropped_alike", **alike.slice(:code, :title)) }
  end
end
