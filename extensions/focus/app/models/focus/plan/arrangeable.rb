module Focus
  # What the owner does to a plan with his own hand (P-12): he moves a block, makes it longer or shorter, or takes it out. It is
  # his act (ADR-0003 class 3), on the plan as he saw it (`seal`): on one that changed since, another tab's press included, it is
  # refused. A block goes only where he works, on what is not busy, and never into the past.
  module Plan::Arrangeable
    extend ActiveSupport::Concern

    SHORTEST = 15

    included do
      acts :rearranged, as: :owner_act, undo: ->(event, **) { rearrange(**event.particulars["before"].symbolize_keys) }
    end

    # Whether he moved a block or took one out.
    def changed_by_owner?
      blocks.any?(&:moved) || left_out.any? { it["reason"] == "taken_out" }
    end

    def move(number, seal:, starts_at:, ends_at:, draft: Draft.new)
      block = block_he_saw(number, seal)
      return if block.starts_at == starts_at && block.ends_at == ends_at

      refuse_place(block, starts_at, ends_at, draft)
      rearrange blocks: in_order(blocks - [ block ] + [ block.with(starts_at:, ends_at:, moved: true) ]), left_out:
    end

    def take_out(number, seal:)
      block = block_he_saw(number, seal)

      rearrange blocks: in_order(blocks - [ block ]), left_out: left_out + [ { "task" => block.task, "minutes" => block.minutes, "reason" => "taken_out" } ]
    end

    private
      def rearrange(blocks:, left_out:)
        refuse_to(:rearranged, :not_proposed) unless proposed?
        require_owner_gate(:rearranged, :gate)

        transaction do
          before = { blocks: self[:blocks], left_out: self.left_out }
          update!(blocks:, left_out:)
          track_event :rearranged, particulars: { before:, after: { blocks:, left_out: } }
        end
      end

      def block_he_saw(number, seal)
        require_owner_gate(:rearranged, :gate)
        refuse_to(:rearranged, :not_proposed) unless proposed?
        refuse_to(:rearranged, :changed) unless seal == digest

        blocks.find { it.number == number } || refuse_to(:rearranged, :changed)
      end

      # The plan's blocks as the row keeps them, the earliest first. A block keeps its number.
      def in_order(blocks) = blocks.sort_by(&:starts_at).map(&:dump)

      def refuse_place(block, from, to, draft)
        hours = draft.hours((starts_on..ends_on).to_a)

        reason, field =
          if to <= from || (to - from) < SHORTEST.minutes then [ :too_short, :end ]
          elsif [ from, to ].any? { it.min % 15 != 0 || it.sec != 0 } then [ :quarters, :start ]
          elsif from < hours.at(starts_on, "00:00") || to > hours.at(ends_on, "24:00") then [ :other_days, :day ]
          elsif from < draft.now && from != block.starts_at then [ :past, :start ]
          elsif !hours.cover?(from, to) then [ :outside_shift, :start ]
          elsif (event = draft.agenda.busy(from, to).first) then [ :busy, :start ]
          elsif blocks.any? { it.number != block.number && it.overlaps?(from, to) } then [ :taken, :start ]
          end
        refuse_to(:rearranged, reason, field:, **span, title: event&.title.presence || I18n.t("focus.page.busy")) if reason
      end
  end
end
