require "test_helper"

# A live job's step marks (P3-06): ● only while its run runs; a step left journaled as running on a canceled run, as a
# process that died after the cancel leaves it, shows its number, never a step still running.
class RunsHelperTest < ActionView::TestCase
  test "marks a running step by its run's state" do
    step = Run::Step.new(position: 1, state: Run::Step::STATES[:running])

    assert_equal [ "step-primary", "●" ], marks(step, Run.new(status: Run::STATUSES[:running]), interrupted: false)
    assert_equal [ "step-warning", "!" ], marks(step, Run.new(status: Run::STATUSES[:running]), interrupted: true)
    assert_equal [ nil, 2 ], marks(step, Run.new(status: Run::STATUSES[:canceled]), interrupted: false)
  end

  test "marks a step done, failed or to do whatever its run's state" do
    run = Run.new(status: Run::STATUSES[:canceled])

    assert_equal [ "step-success", "✓" ], marks(Run::Step.new(position: 0, state: "feito"), run, interrupted: false)
    assert_equal [ "step-error", "✗" ], marks(Run::Step.new(position: 0, state: "falhou"), run, interrupted: false)
    assert_equal [ nil, 3 ], marks(Run::Step.new(position: 2, state: "a-fazer"), run, interrupted: false)
  end

  private
    def marks(step, run, interrupted:)
      [ run_step_class(step, run:, interrupted:), run_step_mark(step, run:, interrupted:) ]
    end
end
