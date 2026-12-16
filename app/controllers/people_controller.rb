# Pessoas and a person's page (spec/04 §4, K-03; the owner's picks C of `pessoas` and D of `pessoa`). Read-only until
# P3-10 adds new, edit, alias and merge: People and Person::Page compute every part, so the pages ask no query of their
# own and the same number for anyone.
class PeopleController < ApplicationController
  def index
    people = People.new

    @count = people.rows.size
    @groups = people.groups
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
end
