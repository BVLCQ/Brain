# A task the owner ended, asked for again by an agent alone or an unattended run (D-11, #70; Autonomy::TitleWord). What he
# dropped is put to him as a proposal, and nothing is opened; after his yes the same call opens it. One he closed as done was
# no refusal, so it opens again, but from the exact same original, which would only repeat it. A task from the same source as
# one he dropped, or with a title like one's, is opened, and the answer names what he had dropped (`dropped_alike`).
module Task::OpenableAgain
  extend ActiveSupport::Concern

  OPENS = %w[ task_opened task_reopened v2_action_opened v2_action_reopened ].freeze
  CLOSED = Autonomy::TitleWord::Ending.new(ended: -> { where(status: "fechada") }, title: :title, ends: %w[ task_closed v2_action_closed ], backs: OPENS)
  ALIKE_LIMIT = 3

  included do
    ends_titles "descartada", ends: %w[ task_dropped v2_action_dropped ], backs: OPENS
  end

  class_methods do
    # The task, or the proposal that asks the owner for it. Anybody he speaks through opens at once.
    def open_or_propose(title:, source: nil, prov: nil, occurred_on: nil, **given)
      if Current.agent_voice? && (word = title_word(title, source:))
        Proposal.ask(kind: "outro", target: word.record.code, summary: word.sentence, prov:, source:, occurred_on:).first
      else
        open(title:, source:, prov:, occurred_on:, **given)
      end
    end

    def title_word(title, source: nil, among: all)
      super || (done_word(title, source, among) if Codes.split(source)&.first == Original.code_prefix)
    end

    # The tasks closed under this title before he said yes to it again: his yes says the new one repeats none of them.
    def closed_before_his_yes(title)
      word = Autonomy::TitleWord.new(self, title)
      ended = where(status: %w[ descartada fechada ]).select { Folding.same_words?(it.title, title) }
      yes = Proposal.agreement(*ended.map { word.sentence(it) }) if ended.any?
      yes ? ended.select { |task| task.status == "fechada" && task.events.where(id: yes.id.., action: CLOSED.ends).none? } : []
    end

    private
      def done_word(title, source, among)
        same = among.where(source: [ source, Codes.parse(source) ])
        Autonomy::TitleWord.new(self, title, ending: CLOSED, among: same, within: among).then { it if it.event }
      end
  end

  # Merged, or dropped as a duplicate, it is the same thing as another task: its title is spoken for until that one is done.
  def ends_title?(ending)
    super && !(dropped? && same_thing.status == "fechada")
  end

  # One done before then was another month's: he dropped this one knowing it.
  def title_lives?(since) = open? || events.where(action: CLOSED.ends, id: since.id..).exists?

  # What an agent is told beside the task it opened: what the owner dropped from the same source or with a title like it.
  def dropped_alike
    return [] unless Current.agent_voice?

    dropped = Task.where(status: "descartada")
    near = self.class.similar(similarity_profile, among: dropped, limit: nil).map { it[:code] }
    near |= dropped.where(source:).order(:code).pluck(:code) if source.present?
    near.lazy.map { Task.find_by!(code: it) }.select(&:ended_by_owner).first(ALIKE_LIMIT)
      .map { I18n.t("tasks.warnings.dropped_alike", code: it.code, title: it.title) }
  end

  private
    # The task all its duplicates end in. Tasks he dropped as duplicates of each other end in none that stays: any of them
    # answers, since he dropped them all.
    def same_thing
      seen = [ self ]
      seen << seen.last.duplicate_of while seen.last.duplicate_of && seen.uniq.size == seen.size
      seen.last
    end
end
