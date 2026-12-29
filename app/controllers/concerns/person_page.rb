# What a person's page needs, for the controllers that draw it: its own, and the ones its dialogs open over (Editar,
# Apelidos, Unificar com…). Person::Page computes every part, so the page asks no query of its own and the same number
# for anyone. `@person` is the page's row; a controller that acts on the record keeps it under another name.
module PersonPage
  private
    def load_person_page(person)
      page = Person::Page.new(person)

      @person = page.row
      @owes_me = page.owes_me
      @i_owe = page.i_owe
      @decisions = page.decisions
      @projects = page.projects
      @documents = page.documents
      # Nobody makes a report of the owner to himself.
      @offers = person.owner? ? [] : Extension::PageActs.of("person", person.slug)
      # The dossier ("Leitura atual" and "Da memória", P5-07c): only for a subject other than the owner, and only while
      # a memory provider is on, so a memory-off page asks nothing of memory. The owner is never a subject.
      @dossier = Memory::Dossier.new(person.slug) if !person.owner? && Memory.provider
    end
end
