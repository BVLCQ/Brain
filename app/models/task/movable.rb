# Moving a card between the board's columns (E-20; Brain 2's dropPlan, brainlib/assets/src/extra.js:892-908, ported from
# the panel's JavaScript into the model, so the board only shows the model's answer). A move is the change the column
# means, recorded by the verbs that already say it, in one transaction:
#
# - to Depois: parked, and what was being done goes back to A fazer (`--park --status aberta`);
# - out of Depois: unparked, then the column's status;
# - to A fazer, Fazendo or Bloqueada / aguardando: the status (`aberta`, `fazendo`, `aguardando`).
#
# A task whose blocker is still open moves only to Depois or to Bloqueada / aguardando (Brain 2's "segue bloqueada por",
# extra.js:903-904 and tui/app.py:1564). Feita is closing, which says how (Closeable), and a closed or dropped task comes
# back by reopening, which says why (Reopenable): the board opens those forms, and a move refuses both. Only the owner's
# own list has columns (G-10). Parking is the owner's (Parkable), so a move to or from Depois is too.
module Task::Movable
  extend ActiveSupport::Concern

  # Where a move goes, by Task::Board's column keys.
  COLUMNS = %w[ depois aberta fazendo aguardando ].freeze

  class_methods do
    # The board's column of an open task of the owner's list (Brain 2's column predicates, in their order): put off,
    # held by a blocker or waiting, else its status.
    def column_for(parked:, blocked:, status:)
      if parked
        "depois"
      elsif blocked || status.in?(%w[ bloqueada aguardando ])
        "aguardando"
      else
        status
      end
    end
  end

  def board_column
    self.class.column_for(parked: parked?, blocked: blocked?, status:) if open?
  end

  # Moves the task to a column, recording what the move means; a move to the column it is in records nothing.
  def move_to(column, prov: nil, source: nil, occurred_on: nil)
    provenance = { prov:, source:, occurred_on: }
    column = column.to_s
    refuse_move(column)
    return self if column == board_column

    transaction do
      if column == "depois"
        park(**provenance)
        edit(status: "aberta", **provenance) if status == "fazendo"
      else
        unpark(**provenance) if parked?
        status_for(column).then { edit(status: it, **provenance) unless it == status }
      end
      self
    end
  end

  private
    def refuse_move(column)
      if COLUMNS.exclude?(column)
        refuse_to(:updated, :column_unknown, field: :column, column:, columns: COLUMNS.join(", "))
      elsif list != "mine"
        refuse_to(:updated, :move_not_mine, field: :column, list: I18n.t(list, scope: "tasks.lists"))
      elsif !open?
        refuse_to(:updated, :move_not_open, field: :column, status: I18n.t(status, scope: "tasks.statuses"))
      elsif column.in?(%w[ aberta fazendo ]) && (blockers = blocked_by.active.order(:code).pluck(:code)).any?
        refuse_to(:updated, :still_blocked, field: :column, blockers: blockers.join(", "))
      end
    end

    def status_for(column)
      column == "aguardando" ? "aguardando" : column
    end
end
