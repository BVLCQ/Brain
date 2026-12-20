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

    # What the gate shows before the owner confirms: who stays, and what goes to them.
    def gate_preview
      survivor = Person.resolve(@checked_params["into"])
      moving = @record.merge_preview(survivor)

      [ t("forms.people.merge.preview.into", name: survivor.name, slug: survivor.slug),
        t("forms.people.merge.preview.moves", tasks: moving[:tasks] + moving[:involvements], decisions: moving[:decisions],
          documents: moving[:documents], projects: moving[:projects]),
        (t("forms.people.merge.preview.aliases", names: moving[:aliases].join(", ")) if moving[:aliases].any?),
        (t("forms.people.merge.preview.why", why: @checked_params["why"]) if @checked_params["why"].present?) ].compact
    end

    def merge_form(values: {})
      form_for(:create, url: person_merge_path(@record), values:, back: person_path(@record), title_values: { name: @record.name })
    end

    def render_page(status)
      load_person_page(@record.survivor)
      render "people/show", status:
    end

    def refused_form(error)
      merge_form(values: submitted(:create)).refused(error)
    end
end
