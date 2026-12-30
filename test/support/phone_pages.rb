require "support/route_pages"

# The pages a phone of his opens (P8-15's list), as the code has them: what the routes lead to, the forms over a page and what only a phone has.
module PhonePages
  # What a phone opens over a page: the forms, which RoutePages leaves to their own tests.
  FORMS = %w[ /tarefas/nova /tarefas/TASK-0901/editar /tarefas/TASK-0901/prazo /tarefas/TASK-0901/conclusao/nova /decisoes/nova /conquistas/nova /documentos/notas/nova ].freeze
  # What the computer has not.
  OF_THE_PHONE = %w[ /celular/icone /celular/icone?aparelho=android ].freeze
  # What answers a form that asks, and no page.
  ANSWERS = %w[ form_options#show form_previews#show ].freeze

  # Every page of Brain's, each extension's among them. A phone is sent to the computer for some.
  def every_page
    turn_on(*Rails.root.glob("extensions/*/extension.yml").map { it.dirname.basename.to_s })
    type = Brain::Extensions.registry.package("reports").types.sole
    in_person { Brain::Extensions.run("reports.generate") { ExtensionRecord.generate(type, { "tipo" => "projeto", "projeto" => "PROJ-91" }) } }

    (RoutePages.all + FORMS + OF_THE_PHONE + %w[ /relatorios/REL-0001 ]).tap do |pages|
      opened = pages.map { Rails.application.routes.recognize_path(it).values_at(:controller, :action).join("#") }
      phones = RoutePages.routes.map { RoutePages.endpoint(it) }.uniq.select { |endpoint| endpoint.split("#").then { |name, action| "#{name.camelize}Controller".constantize.open_to_a_phone?(action, verb: "GET", params: {}) } }
      assert_empty phones - opened - ANSWERS, "a page a phone opens, and no test does"
    end
  end

  def phone_pages = every_page.select { Phone::Door.open_to("GET", it[/\A[^?]*/]) == :device }
end
