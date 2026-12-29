# Apelidos (Brain 2's `person alias <id> <aliases…>`, the TUI's `a`): the other names a person answers to, the one editor
# of that fact. It adds names (`add`) and takes them off (`remove`), each compared folded (accents, case and every kind of
# space); a name another person also answers to is kept, with a warning, since resolving it will then ask which one
# (Pessoas lists it among the identities in doubt).
class People::AliasesController < ApplicationController
  include Formable, PersonPage

  command "people.alias", on: :update, kind: :fact, owner_word: :guarded, scope: :aliases, ui: true, inverse: "events.undo",
    params: {
      add: { type: :strings, input: :list, max_items: 50 },
      remove: { type: :strings, input: :list, max_items: 50 }
    }.merge(Brain::Commands::Declaration::PROVENANCE),
    example: { add: [ "Mari-demo Confeiteira" ] }

  before_action :set_person

  # Apelidos (a), the dialog over the person's page. A merged person's aliases are edited on the person who absorbed
  # them, as Editar does: the dialog opens there, and an edit sent to the merged slug is refused (`merged_person`).
  def edit
    return redirect_to(edit_person_aliases_path(@record.survivor)) if @record.merged_into

    show_form aliases_form
  end

  def update
    given = submitted(:update)
    added = Array(given[:add])
    before = @record.revision_state
    @record.revise(aliases: aliases_after(added, Array(given[:remove])), **provenance)
    @shared = @record.shared_aliases.slice(*@record.aliases.map(&:name).select { |name| added.any? { Folding.fold(it) == Folding.fold(name) } })

    respond_to do |format|
      format.html { redirect_to person_path(@record), status: :see_other, notice: notice(changed: before != @record.revision_state) }
      format.json { render :update, layout: "command" }
    end
  end

  private
    def set_person
      @record = Person.find_by!(slug: params[:person_id])
    end

    # The list the person answers to after the edit: what they had, without what is removed, with what is added.
    def aliases_after(added, removed)
      gone = removed.map { Folding.fold(it) }.to_set
      @record.aliases.map(&:name).reject { gone.include?(Folding.fold(it)) } + added
    end

    def notice(changed:)
      words = [ t(changed ? "forms.people.alias.done" : "forms.people.alias.unchanged", name: @record.name) ]
      words += @shared.map { |name, slugs| t("forms.people.alias.shared", alias: name, people: slugs.join(", ")) }
      words.join(" ")
    end

    def aliases_form(values: {})
      form_for(:update, url: person_aliases_path(@record), method: :patch, values:, back: person_path(@record), title_values: { name: @record.name })
    end

    def render_page(status)
      load_person_page(@record.survivor)
      render "people/show", status:
    end

    def refused_form(error)
      @record || set_person # a refusal of the params comes before it is loaded (Commandable)
      aliases_form(values: submitted(:update)).refused(error)
    end
end
