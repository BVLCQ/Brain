# Pessoas and a person's page (spec/04 §4, K-03; the owners' picks C of `pessoas` and D of `pessoa`), and the form that
# adds a person (P3-03; "Nova pessoa" is also what a combobox creates inline). People and Person::Page compute every
# part, so the pages ask no query of their own and the same number for anyone. Edit, alias and merge are P3-10's.
class PeopleController < ApplicationController
  include Formable

  command "people.add", on: :create, kind: :fact, scope: :person, ui: true, irreversible: true,
    params: {
      name: { type: :string, required: true, max: 200 },
      slug: { type: :string, max: Person::SLUG_LIMIT },
      aliases: { type: :strings, input: :list },
      role: { type: :string, max: 200 },
      relation: { type: :string, max: 200 },
      email: { type: :string, max: 320 }
    }.merge(Brain::Commands::Declaration::PROVENANCE),
    example: { name: "Fulana de Tal", aliases: [ "Fu" ], role: "contadora", relation: "fornecedora", source: "reunião de 14/12" }

  def index
    load_people
  end

  # A merged person's page is the one of the person who absorbed them.
  def show
    person = Person.find_by!(slug: params[:id])
    return redirect_to(person_path(person.survivor)) if person.merged_into

    page = Person::Page.new(person)

    @person = page.row
    @owes_me = page.owes_me
    @i_owe = page.i_owe
    @decisions = page.decisions
    @projects = page.projects
    @documents = page.documents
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

  private
    def load_people
      people = People.new

      @count = people.rows.size
      @groups = people.groups
    end

    def render_page(status)
      load_people
      render :index, status:
    end

    def refused_form(error)
      form_for(:create, url: people_path, back: people_path, values: submitted(:create)).refused(error)
    end
end
