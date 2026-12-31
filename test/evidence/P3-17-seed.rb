# P3-17's evidence: 130 more documents of the bakery's, over two years, after bin/rails demo:reset. Some have two people or two projects,
# some none, and five wait in the inbox.
KINDS = [
  [ "meetings", "reuniao", "Visita à obra da galeria", %w[ voce caio-demo ], 1 ], [ "documents", "documento", "Nota fiscal · farinha", %w[ sonia-demo ], 0 ],
  [ "documents", "documento", "Ficha técnica · focaccia", %w[ marina-demo heitor-demo ], 2 ], [ "slack", "conector", "#padaria-socios", %w[ voce marina-demo ], 0 ],
  [ "notes", "nota", "Ideia para o pão de queijo", [], 1 ], [ "connectors", "conector", "E-mail · impostos do mês", %w[ sonia-demo ], 0 ],
  [ "images", "documento", "Foto da obra · fachada", %w[ caio-demo ], 1 ]
].freeze

projects = Project.order(:id).pluck(:code)
Event.suppressing_turbo_broadcasts do
  130.times do |number|
    kind, says, title, people, plan = KINDS[number % KINDS.size]
    day = Current.today - (number * number / 24)
    original = Current.set(**DemoContent::OWNER) do
      Original.capture(io: StringIO.new("#{title}, #{number}\n"), filename: "#{kind}-#{day.iso8601}-#{number}.md", kind:, captured_at: day.in_time_zone(Current.zone) + 9.hours)
    end
    next if number < 5

    Current.set(**DemoContent::AGENT) do
      Artifact.write(original:, kind: says, title: "#{title} · #{day.strftime("%d/%m")}", summary: "#{title}.", people:, projects: projects.rotate(number).first(plan),
        occurred_on: day, prov: "observado", source: original.code)
      original.process(prov: "observado", source: original.code)
    end
  end
end
