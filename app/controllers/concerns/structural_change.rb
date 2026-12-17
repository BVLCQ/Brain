# The structural gate of a goal or a project (D-04, spec/04 §5, P3-09): adding, editing, closing or removing one shows
# the owner exactly what changes, before and after, and asks a reason (Gateable's `structural` gate). The change is
# worked out first, written nowhere (PlanChange::Draft, from the model's own code), so the dialog shows the diff the
# PlanChange will keep, word for word, and the gate binds the node as it stands and that diff: a node that changes (or
# gains a child a removal would take) after the dialog opened refuses the ticket, and the dialog opens again on the new diff.
#
# Before the gate asks anything:
# - a voice that may never shape the tree is refused (an agent alone, the system; nobody present, D-10);
# - what the model would refuse (a title, a status, an unknown owner, a node with history) is refused, so the owner never
#   types a reason for a change that cannot be made: a form comes back with the refusal beside its field, and a
#   button's page says it in a toast;
# - a change that changes nothing says so ("nada mudou") and records nothing, as Brain 2's `plan edit` did.
#
#   structural :update, event: "goal_revised"
#
#   def structural_node  = the node the change acts on (nil for an addition)
#   def structural_draft = the PlanChange::Draft of the change, memoised
#   def structural_back  = the page the owner returns to
module StructuralChange
  extend ActiveSupport::Concern

  included do
    class_attribute :structural_events, instance_accessor: false, default: {}.freeze

    before_action :check_structural_change, if: :structural_action?

    rescue_from Brain::Error::Validation, Brain::Error::NotFound, Brain::Error::Ambiguous, with: :refuse_structural_change
  end

  class_methods do
    # An action that shapes the tree, and the event it records (the gate's refusal names it).
    def structural(action, event:)
      self.structural_events = structural_events.merge(action.to_s => event.to_s).freeze
    end
  end

  private
    def structural_action?
      self.class.structural_events.key?(action_name)
    end

    def check_structural_change
      PlanChange.gate(self.class.structural_events.fetch(action_name))
      respond_unchanged unless structural_draft.changed?
    end

    def structural_node = nil

    # The node as it stands and the lines the dialog showed of the change (a removal's names what goes with it), beside
    # what the call carries: the approval holds for this diff only, and a child added since refuses the ticket.
    def gate_payload
      node = structural_node
      structural_action? && node ? super.merge("node" => node.state.as_json, "lines" => structural_draft.lines) : super
    end

    def gate_preview
      structural_action? ? structural_draft.lines : super
    end

    # Cancelar goes back to the page the change was asked from, under the form, never to the form it would reopen.
    def gate_back
      structural_action? ? structural_back : super
    end

    def respond_unchanged
      node = structural_node

      respond_to do |format|
        format.html { redirect_to structural_back, status: :see_other, notice: t("planning.writes.unchanged", code: node.code) }
        format.json { render "planning/unchanged", layout: "command", locals: { node: } }
      end
    end

    # A form puts the refusal beside its field (Formable); a button's page, in a toast; the JSON face, in F-06's shape.
    def refuse_structural_change(error)
      if form_post? && respond_to?(:refused_form, true) && action_name.in?(%w[ create update ])
        refuse_command(error)
      elsif form_post?
        redirect_to structural_back, status: :see_other, alert: Form::Definition.owner_words(error.message)
      else
        respond_to?(:refuse_command, true) ? refuse_command(error) : render_error(error)
      end
    end
end
