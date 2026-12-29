# Pessoas and a person's page (spec/04 §4, K-03; the owners' picks C of `pessoas` and D of `pessoa`), and the form that
# adds a person (P3-03; "Nova pessoa" is also what a combobox creates inline) and the one that edits them (Editar, P3-10).
# People and Person::Page compute every part, so the pages ask no query of their own and the same number for anyone.
# Apelidos and Unificar com… are People::AliasesController's and People::MergesController's.
class PeopleController < ApplicationController
  include Formable, PersonPage

  phone_pages :index, :show

  command "people.add", on: :create, kind: :fact, owner_word: "someone he merged still answers by their name and slug, so adding them again is refused as taken", scope: :person, ui: true, irreversible: true,
    params: {
      name: { type: :string, required: true, max: 200 },
      slug: { type: :string, max: Person::SLUG_LIMIT },
      aliases: { type: :strings, input: :list },
      role: { type: :string, max: 200 },
      relation: { type: :string, max: 200 },
      email: { type: :string, max: 320 }
    }.merge(Brain::Commands::Declaration::PROVENANCE),
    example: { name: "Fulana de Tal", aliases: [ "Fu" ], role: "contadora", relation: "fornecedora", source: "reunião de 14/12" }
  # Editar: who they are. The other names they answer to are Apelidos' (one editor per fact), and the owner's own name,
  # role and e-mail are his profile's (C-10).
  command "people.update", on: :update, kind: :fact, owner_word: :guarded, scope: :person, ui: true, inverse: "events.undo",
    params: {
      name: { type: :string, max: 200 },
      role: { type: :string, max: 200 },
      relation: { type: :string, max: 200 },
      email: { type: :string, max: 320 }
    }.merge(Brain::Commands::Declaration::PROVENANCE),
    example: { role: "sócia, chef de confeitaria e compras" }

  def index
    load_people
  end

  # A merged person's page is the one of the person who absorbed them.
  def show
    person = Person.find_by!(slug: params[:id])
    return redirect_to(person_path(person.survivor)) if person.merged_into

    load_person_page(person)
  end

  # Nova pessoa (n), the dialog over the list.
  def new
    show_form form_for(:create, url: people_path, back: people_path)
  end

  def create
    given = submitted(:create)
    @person = Person.add(name: given[:name], slug: given[:slug].presence, aliases: given[:aliases] || [], role: given[:role], relation: given[:relation],
      email: given[:email], **provenance)

    respond_to do |format|
      format.html { redirect_to person_path(@person), status: :see_other, notice: t("forms.people.add.done", name: @person.name) }
      format.json { render :create, layout: "command", status: :created }
    end
  end

  # Editar (e), the dialog over the person's page with their fields as they are. A merged person is edited as the person
  # who absorbed them, and the owner in his profile, the one editor of his name, role and e-mail (C-10).
  def edit
    person = find_person
    return redirect_to(edit_person_path(person.survivor)) if person.merged_into
    return redirect_to(settings_profile_path, notice: t("forms.people.update.in_profile")) if person.owner?

    show_form edit_form(person)
  end

  def update
    @person = find_person
    before = @person.revision_state
    @person.revise(**submitted(:update).symbolize_keys.except(:prov, :source), **provenance)
    @warnings = before[:name] == @person.name ? [] : name_warnings

    respond_to do |format|
      format.html do
        redirect_to person_path(@person), status: :see_other,
          notice: [ t(before == @person.revision_state ? "forms.people.update.unchanged" : "forms.people.update.done", name: @person.name), *@warnings ].join(" ")
      end
      format.json { render :update, layout: "command" }
    end
  end

  private
    def find_person
      Person.find_by!(slug: params[:id])
    end

    # A new name someone else already answers to is kept, with a warning, as Apelidos warns of a shared alias.
    def name_warnings
      slugs = @person.name_shared_with
      slugs.any? ? [ t("forms.people.update.shared", name: @person.name, people: slugs.join(", ")) ] : []
    end

    def edit_form(person, values: {})
      original = { "name" => person.name, "role" => person.role, "relation" => person.relation, "email" => person.email.presence }

      form_for(:update, url: person_path(person), method: :patch, values: original.merge(values.stringify_keys), originals: original, changed_only: true,
        back: person_path(person), title_values: { name: person.name })
    end

    def load_people
      people = People.new

      @count = people.rows.size
      @groups = people.groups
      @in_doubt = people.in_doubt
    end

    def render_page(status)
      if action_name.in?(%w[ edit update ])
        load_person_page(find_person.survivor)
        render :show, status:
      else
        load_people
        render :index, status:
      end
    end

    def refused_form(error)
      if action_name.in?(%w[ edit update ])
        edit_form(find_person, values: submitted(:update)).refused(error)
      else
        form_for(:create, url: people_path, back: people_path, values: submitted(:create)).refused(error)
      end
    end
end
