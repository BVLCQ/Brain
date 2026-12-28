require "test_helper"

# The sweeps' page list comes from the routes (#216), so it is only as good as its two hand-kept parts: a route that
# names a record needs a sample, and a route that is not a page needs its reason.
class RoutePagesTest < ActiveSupport::TestCase
  include TestExtension

  test "sweeps every GET route of the app but the ones it excludes, each with its reason" do
    endpoints = RoutePages.routes.map { RoutePages.endpoint(it) }

    assert_empty RoutePages::EXCLUDED.keys - endpoints, "an exclusion names no route"
    assert_empty RoutePages::SAMPLES.keys - endpoints, "a sample names no route"
    RoutePages::EXCLUDED.each { |endpoint, reason| assert reason.strip.present?, "#{endpoint} is excluded with no reason" }
    RoutePages.routes.select { it.required_parts.any? }.each do |route|
      assert RoutePages::EXCLUDED.key?(RoutePages.endpoint(route)) || RoutePages::SAMPLES.key?(RoutePages.endpoint(route)),
        "#{RoutePages.endpoint(route)} names a record and has neither a sample nor an exclusion"
    end
  end

  test "takes a route that answers several verbs, one of them GET, and refuses one that names none" do
    route = ->(verb, controller = "tasks") { Struct.new(:verb, :defaults).new(verb, { controller:, action: "index" }) }

    assert_equal 1, RoutePages.routes([ route.("GET|POST") ]).size
    assert_equal 1, RoutePages.routes([ route.("GET") ]).size
    assert_empty RoutePages.routes([ route.("POST|DELETE") ])
    assert_empty RoutePages.routes([ route.("", "rails/pwa") ]), "a route outside the controllers is owner_guard_test's OUTSIDE"
    assert_includes assert_raises(ArgumentError) { RoutePages.routes([ route.("") ]) }.message, "every verb"
  end

  test "knows what to open of every page an extension registers, with records or declared recordless" do
    turn_on_test_extension
    roots = Brain::Extensions.registry.entries(:page).map { it.attributes[:path] }
    declared = RoutePages::EXTENSION_RECORDS.keys + RoutePages::EXTENSION_RECORDLESS

    assert_operator roots.size, :>=, 3
    assert_empty roots - RoutePages::EXTENSION_RECORDS.keys - RoutePages::EXTENSION_RECORDLESS, "a page of an extension that the sweeps know no record of"
    assert_empty RoutePages::EXTENSION_RECORDLESS & RoutePages::EXTENSION_RECORDS.keys, "a page declared both with records and recordless"
    assert_empty declared - roots, "a declared page no extension registers"
  end

  test "lists each page once, the samples' records held by the fixtures" do
    pages = RoutePages.core

    assert_equal pages.uniq, pages
    assert_includes pages, "/"
    assert_includes pages, "/configuracoes/saude"
    assert_includes pages, "/tarefas?vista=lista"
    assert_not_includes pages, "/dev/session"
    RoutePages::SAMPLES.each do |key, paths|
      paths.each do |path|
        assert_equal key, Rails.application.routes.recognize_path(path).values_at(:controller, :action).join("#"), "#{path} is a sample of #{key}"
      end
    end
    RoutePages::SAMPLES.values.flatten.each do |path|
      assert Codes.parse(path.split("/").last).nil? || Nav.record_path(path.split("/").last) == path, path
    end
  end

  test "adds the pages, records, tabs and settings panels of the extensions that are on, and the off page of the others" do
    assert_equal %w[ /foco /foco/FOCUS-0901 /portfolio /portfolio/OPP-0092 /portfolio/pastas /portfolio/pastas/OPP-0091 /portfolio/processos /portfolio/processos/PROC-0091 /fornadas /fornadas/BATCH-0001 /relatorios ].sort,
      RoutePages.extensions.sort

    turn_on_test_extension
    assert_equal %w[ /fornadas /fornadas/BATCH-0001 /configuracoes/fornadas /planejamento/GOAL-91?aba=fornadas ],
      RoutePages.extensions - %w[ /foco /foco/FOCUS-0901 /portfolio /portfolio/OPP-0092 /portfolio/pastas /portfolio/pastas/OPP-0091 /portfolio/processos /portfolio/processos/PROC-0091 /relatorios ]

    Current.set(presence: "owner") do
      extensions(:processes).turn_on
      extensions(:opportunities).turn_on
    end
    assert_includes RoutePages.extensions, "/portfolio/processos/PROC-0091"
    assert_includes RoutePages.extensions, "/portfolio?aba=matriz"
    assert_includes RoutePages.extensions, "/planejamento/GOAL-91?aba=portfolio"
  end
end
