require "test_helper"

# The routines the extensions add to Auto-sync's round (P4-12, spec/07 §5, spec/11 §5.7): each is a step of its own
# after the agent's, in dependency order (`batches` before `encomendas`, which requires it), run as its extension
# inside the command it names (R5), labelled by its own locale, and skipped with the reason while its extension is
# off. The step the spec fixes on `git_repos` stays step 2, with no extra step for it.
class AutoSync::RoutinesTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper, TestExtension

  STEPS = %w[ services repositories agent batches_count_batches encomendas_pack focus folders memory exports backup brief update ].freeze
  ROUTINE_STEPS = %w[ batches_count_batches encomendas_pack ].freeze

  setup do
    stub_request(:get, Update::Source::DEFAULT_URL).to_return(body: "[]")
    Batches::Count::RUNS.clear
    Encomendas::Pack::RUNS.clear
    AutoSync.define
  end

  teardown do
    unload_test_extension
    AutoSync.define
  end

  test "adds the extensions' routines to the round after the agent, in dependency order, owned and labelled" do
    kind = Run.kinds.fetch("auto_sync")

    assert_equal STEPS, kind.steps.map(&:key)
    assert_equal [ "Repositórios", "Fornadas do dia", "Encomendas do dia" ],
      %w[ repositories batches_count_batches encomendas_pack ].map { kind.label(it) }
    assert_equal [ "git_repos", "batches", "encomendas", "focus", "opportunity_drive", "hindsight" ], kind.steps.map(&:owner).compact
    assert_equal [ false, true, false ],
      [ kind[:agent].idempotent, kind[:batches_count_batches].idempotent, kind[:encomendas_pack].idempotent ],
      "a routine's step is idempotent when its command only reads, and not when it writes (a crash stops it for the owner)"
    assert_equal [ "repositories" ], kind.steps.select { it.owner == "git_repos" }.map(&:key), "the step the spec fixes stays one"
  end

  test "turns the chain on and runs both routines in order as their extensions, with the words of each step" do
    turn_on_test_extension
    encomendas = Extension.create!(name: "encomendas", version: "1.0.0")
    acting_as(:owner) { encomendas.turn_on }
    assert Extension.on.exists?(name: "batches"), "the chain turned what the routine depends on on first"

    run = acting_as(:owner) { AutoSync.start_now }
    assert_equal STEPS, run.reload.steps.map(&:key)
    assert_equal [ "Fornadas do dia", "Encomendas do dia" ], run.steps.where(key: ROUTINE_STEPS).order(:position).pluck(:label)
    run.execute_now

    run.reload
    assert run.succeeded?, run.steps.map { |it| [ it.key, it.state, it.message ] }.inspect
    assert_equal [ "feito", "feito" ], run.steps.where(key: ROUTINE_STEPS).order(:position).pluck(:state)
    assert_equal [ "Rotina de Fornadas concluída.", "Rotina de Encomendas concluída." ],
      run.steps.where(key: ROUTINE_STEPS).order(:position).pluck(:message)
    assert_equal [ 2 ], Batches::Count::RUNS.uniq, "the routine ran as batches, inside its command, over the shelf"
    assert_equal [ 2 ], Encomendas::Pack::RUNS.uniq, "the dependent routine read what batches exports, after its routine"
  end

  test "refuses a routine of the round without the words of its step in the extension's locale, once the app is up" do
    turn_on_test_extension
    encomendas = Extension.create!(name: "encomendas", version: "1.0.0")
    acting_as(:owner) { encomendas.turn_on }
    AutoSync.define

    steps = I18n.backend.translations.fetch(:"pt-BR").fetch(:runs).fetch(:kinds).fetch(:auto_sync).fetch(:steps)
    steps.delete_if { |key, _| key.to_s == "encomendas_pack" }

    error = assert_raises(Brain::Extensions::Refused) { AutoSync.check_step_labels }
    assert_equal :routine_label_missing, error.reason
    assert_includes error.message, "runs.kinds.auto_sync.steps.encomendas_pack"
    assert_no_match(/translation missing/i, error.message)
  ensure
    TestExtension.reload_texts
  end

  test "keeps the words of every step the loaded extensions registered, and holds them for the fixed ones" do
    turn_on_test_extension
    encomendas = Extension.create!(name: "encomendas", version: "1.0.0")
    acting_as(:owner) { encomendas.turn_on }
    AutoSync.define

    assert_nothing_raised { AutoSync.check_step_labels }
  ensure
    unload_test_extension
    AutoSync.define
  end

  test "skips a routine whose extension is off, with the reason, and runs the rest" do
    turn_on_test_extension
    Extension.create!(name: "encomendas", version: "1.0.0")
    acting_as(:owner) { Extension.find_by(name: "encomendas").turn_off }

    run = acting_as(:owner) { AutoSync.start_now }.tap(&:execute_now)

    assert run.reload.succeeded?
    assert_equal [ "feito", "pulado" ], run.steps.where(key: ROUTINE_STEPS).order(:position).pluck(:state)
    assert_equal [ "Rotina de Fornadas concluída.", "extensão Encomendas desligada: nada a rodar" ],
      run.steps.where(key: ROUTINE_STEPS).order(:position).pluck(:message)
    assert_equal [ 2 ], Batches::Count::RUNS.uniq
    assert_empty Encomendas::Pack::RUNS, "nothing of an off extension runs"
  end
end
