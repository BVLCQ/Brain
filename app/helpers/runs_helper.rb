# A live job's card (E-12, U3; the owner's pick A of `estados`): the run's state as a badge, and each step as daisyUI's
# step, its mark ✓, ✗ or its number, and its colour.
module RunsHelper
  STATE_BADGES = {
    "na-fila" => "badge-ghost", "rodando" => "badge-info badge-soft", "falhou" => "badge-error badge-soft",
    "interrompido" => "badge-warning badge-soft", "concluido" => "badge-success badge-soft", "cancelado" => "badge-ghost"
  }.freeze

  def run_state_badge(state)
    tag.span role: "status", class: "flex items-center gap-1", data: { run_state: state } do
      safe_join([
        (tag.span(class: "loading loading-spinner loading-xs", aria: { hidden: true }) if state == Run::STATUSES[:running]),
        tag.span(t(state, scope: "runs.states"), class: "badge badge-sm #{STATE_BADGES.fetch(state)}")
      ].compact)
    end
  end

  # A step journaled as running shows ● only while its run is running: ! when no process runs it (interrupted), and its
  # number once the run was canceled, as no process will end it.
  def run_step_class(step, run:, interrupted:)
    if step.done? then "step-success"
    elsif step.failed? then "step-error"
    elsif step.running? && run.running? then interrupted ? "step-warning" : "step-primary"
    end
  end

  def run_step_mark(step, run:, interrupted:)
    if step.done? then "✓"
    elsif step.failed? then "✗"
    elsif step.running? && run.running? then interrupted ? "!" : "●"
    else step.position + 1
    end
  end
end
