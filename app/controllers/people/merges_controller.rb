# Unificar com… (Brain 2's `person merge <id> --into <keep>`, spec/02 §4): this person is a duplicate of another, who
# stays. The owner's act (ADR-0003 class 3), in person or relayed with his words: an agent alone and nobody present are
# refused. The `confirm` gate shows what goes to the person who stays before anything moves; Desfazer takes it all back
# (Person::Mergeable, through `events.undo`).
class People::MergesController < ApplicationController
  include Formable, PersonPage

  command "people.merge", on: :create, kind: :owner_act, gate: :confirm, scope: :merge, ui: true, inverse: "events.undo",
    params: {
      into: { type: :string, required: true, input: :combobox, source: :people, max: 200 },
      why: { type: :string, max: 2_000, input: :textarea }
    },
    example: { into: "heitor-demo", why: "é a mesma pessoa, registrada duas vezes" }

  before_action :set_person

  # Unificar com… (u), the dialog over the duplicate's page.
  def new
    show_form merge_form
  end

  def create
    given = submitted(:create)
    @survivor = @record.merge(into: given[:into], reason: given[:why].presence)

    respond_to do |format|
      format.html { redirect_to person_path(@survivor), status: :see_other, notice: t("forms.people.merge.done", from: @record.name, into: @survivor.name) }
      format.json { @survivor = Person.includes(:aliases).find(@survivor.id); render :create, layout: "command" }
    end
  end

  private
    def set_person
      @record = Person.find_by!(slug: params[:person_id])
    end

    # Who goes and who stays, and everything that goes to them: shown, bound and written as one (Person::Merge).
    def gate_plan
      @record.merge_plan(@checked_params["into"], reason: @checked_params["why"])
    end

    def merge_form(values: {})
      form_for(:create, url: person_merge_path(@record), values:, back: person_path(@record), title_values: { name: @record.name })
    end

    def render_page(status)
      load_person_page(@record.survivor)
      render "people/show", status:
    end

    def refused_form(error)
      @record || set_person # a refusal of the params comes before it is loaded (Commandable)
      merge_form(values: submitted(:create)).refused(error)
    end
end
