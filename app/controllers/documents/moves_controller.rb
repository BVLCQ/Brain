# The drop zone's move (E-16, P3-12c): the owner brings files or folders from this machine into Brain, and the files leave
# their place. It is his act behind the `confirm` gate. The dialog shows every file the move takes and what it leaves, and
# the ticket binds those very files, each by its path, size, times and place on the disk: one added, removed, changed or
# swapped since refuses the ticket and opens the dialog again with what is there now.
#
# The gate's transaction holds only the rows. The files are copied before it, and leave their place after it commits
# (Original::Drop), so the answer, which says what really left, is built last. So the disk is looked at twice, each time
# from nothing: before the transaction, only to know whether to copy, and inside it, where the gate decides (Gateable).
class Documents::MovesController < ApplicationController
  include DropAnswers

  # No callback here loads what the act rests on, and the files are copied before the act takes the one write lock.
  skip_around_action :hold_gate

  command "inbox.move", on: :create, kind: :owner_act, gate: :confirm, inverse: "events.undo", ui: true, params: DropAnswers::PARAMS,
    scope: :document, example: { paths: [ "/Users/voce/Documentos/contratos-antigos" ] }

  def create
    @drop.record(**provenance)
  end

  private
    # The copies nobody recorded go, however the request ends.
    def process_action(*)
      super
    ensure
      @drop&.clear
    end

    # Before the transaction: the copies are made only for a call the gate would let through. It opens no dialog itself.
    def prepare_gated_act
      @drop = plan_drop
      admit Gate.new(declared_command, payload: payload_of(@drop), destination: gate_destination)
      @drop.stage
    rescue Brain::Error::GateRequired
      # The gate says it, inside the transaction.
    end

    # Inside it: the files as the disk has them now, which is what the dialog shows and its ticket binds.
    def gate_payload
      @found = plan_drop
      payload_of(@found)
    end

    def plan_drop = Original::Drop.new(paths:, move: true)

    def payload_of(drop) = { "paths" => paths, "files" => drop.manifest }

    # The answer that counts lets through only the files seen before the transaction, which are the ones copied: not files
    # that were away then and came back, though the ticket is good for them, nor others a relay, with no ticket, would take.
    def admit(gate)
      super.tap do
        if @found && @found.manifest != @drop.manifest
          raise Brain::Error::GateRequired, t("gates.refusals.payload_changed", action: gate.name)
        end
      end
    end

    # The action answers nothing while the transaction is open.
    def default_render(*)
    end

    def answer_gated_act
      answer_drop moved_line
    end

    # Every file, one to a line, whatever their number (a drop has at most 50), and what stays.
    def gate_preview
      left_out = @found.lists.flat_map { |list, items| left_out_lines(list, items) }
      one_way = @found.plan.one_way
      files = @found.plan.files.map(&:path).map do |path|
        Gate::Line.say(one_way.include?(path) ? "documents.move.preview_one_way" : "documents.move.preview_file", path: path.to_s)
      end
      hidden = (Gate::Line.say("documents.move.preview_hidden", count: @found.hidden) if @found.hidden.positive?)

      [ *(files.presence || Gate::Line.say("documents.move.preview_nothing")), *left_out, hidden ].compact
    end

    # Said before he confirms, and with the disk's name: what Desfazer cannot take back.
    def gate_warning
      if (one_way = @found.plan.one_way).any?
        disks = one_way.map { @found.plan.volumes[it].name }.uniq
        Gate::Line.say("documents.move.one_way", count: one_way.size, disks:)
      end
    end

    def left_out_lines(list, items)
      shown = items.first(Original::Drop::LISTED).map { Gate::Line.say("documents.move.left_out.#{list}", path: it.to_s) }
      items.size > shown.size ? [ *shown, Gate::Line.say("documents.move.preview_left_out_more", count: items.size - shown.size) ] : shown
    end

    # What happened, counted after the commit: the files that left, and those whose copy Brain has and that did not.
    def moved_line
      stayed = @drop.left_behind.size + @drop.parked.size
      gone = @drop.captured.size - stayed

      if @drop.captured.empty? then nothing_brought
      elsif stayed.zero? then t("documents.drop.moved", count: gone)
      elsif gone.zero? then t("documents.drop.none_left", count: stayed)
      else t("documents.drop.moved_some", moved: t("documents.drop.moved", count: gone), stayed: t("documents.drop.stayed", count: stayed))
      end
    end
end
