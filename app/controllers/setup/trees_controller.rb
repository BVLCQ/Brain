# Continuar on Goals e projetos, and Aprovar e criar (`c`), the same form that stays on the step: the tree he typed
# (Setup::Tree) goes behind one structural gate, which shows and binds every line of it, and is written whole. It is a page's
# write and no command: an agent, relaying him or alone, has `plan.add_goal` and its kin, one node at a time.
class Setup::TreesController < Setup::BaseController
  GATE = Brain::Commands::Declaration.build("setup.plan_tree", controller_path: "setup/trees", action: :create, kind: :owner_act,
    gate: :structural, inverse: "events.undo", scope: :tree, params: GoalsController::STRUCTURAL.slice(:reason), example: {}, ui: true,
    summary_key: "gates.acts.setup.plan_tree")
  KEYS = %w[ goals onward reason ].freeze

  before_action :refuse_tree, unless: :accepted?
  rescue_from(Brain::Error) { refuse_tree it.message }

  def create
    if tree.blank?
      closed = Setup::Skip.new(step).settle
    else
      tree.create(reason: gate_reason)
      created = t("setup.trees.create.done", counts: tree.counts.map { |level, count| t("setup.trees.counts.#{level}", count:) }.to_sentence)
      closed = tree.closed
    end

    redirect_to onward? ? onward_path(step) : step.path, status: :see_other,
      notice: [ created, *closed.map { t("setup.answers.create.closed", code: it.code) } ].compact.join(" ").presence
  end

  private
    def setup = @setup ||= Setup.new
    def step = setup.find("planejamento")

    def tree
      @given_tree ||= Setup::Tree.new(goals: given["goals"])
    rescue ArgumentError
      raise ActionController::BadRequest
    end

    # An editor with no line in it sends no tree at all.
    def given
      @given ||= params.fetch(:tree) { ActionController::Parameters.new }.then do |sent|
        raise ActionController::BadRequest unless sent.is_a?(ActionController::Parameters) && (sent.keys - KEYS).empty?
        sent.to_unsafe_h
      end
    end

    # Continuar goes on; Aprovar e criar stays, to show what it made.
    def onward? = given["onward"] == "1"

    # Continuar with nothing typed goes on when the plan has a goal already.
    def accepted?
      tree.blank? ? onward? && setup.settled?(step) : tree.valid?
    end

    # What he typed comes back with each refusal beside its line, in place of the form and of a dialog open over it.
    def refuse_tree(message = nil)
      tree.valid?
      load_step step, form: tree
      @refusal = message

      respond_to do |format|
        format.html { render "setup/steps/show", status: :unprocessable_entity }
        format.turbo_stream do
          render turbo_stream: [ turbo_stream.update("gate", ""), turbo_stream.replace("setup-tree", partial: "setup/steps/tree", locals: { tree: @tree, refusal: @refusal }) ],
            status: :unprocessable_entity
        end
      end
    end

    # Its gate, which is asked only for a tree with something in it.
    def gate_declaration = (GATE unless tree.blank?)

    def gate_reason
      given["reason"].tap do |reason|
        raise ActionController::BadRequest unless reason.nil? || reason.is_a?(String) && reason.length <= GATE.params.dig("reason", :max)
      end
    end

    def carried_params = tree.to_params.merge("onward" => ("1" if onward?)).compact
    def gate_plan = tree.plan
    def gate_back = step.path

    # The dialog over the step itself, with what he typed under it.
    def show_gate_page
      load_step step, form: tree
      render "setup/steps/show", status: :unprocessable_entity
    end

    # Taking back a goal takes what was made with it, and is refused once anything there changed (PlanNode::Restorable), so one
    # Desfazer has each goal, his approval and the task that closed: a tree has more lines than one undo takes events.
    def undo_event_ids
      Event.where(id: super).where.not(action: %w[ project_added deliverable_added ]).ids
    end
end
