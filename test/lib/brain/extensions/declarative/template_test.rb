require "test_helper"
require "support/package_fixtures"

# A template of a package (P7-01e, ADR-0030 item 18): what it may say, judged as the package loads, what it makes of the
# records, and where it stops. A stranger wrote it, and what it prints.
class Brain::Extensions::Declarative::TemplateTest < ActiveSupport::TestCase
  include PackageFixtures

  Limits = Brain::Extensions::Declarative::Template::Limits
  ORDERS = <<~LIQUID.freeze
    {% assign abertos = records.pedido | where: "pago", false | sort: "total" %}
    Pedidos até {{ today }}: {{ records.pedido | size }}.
    ## Em aberto
    | Cliente | Total | Estado |
    |---|---|---|
    {% for pedido in abertos limit: 2 %}
    | {{ pedido.cliente }} | {{ pedido.total }} | {{ pedido.state }} |
    {% endfor %}

    Somam {{ abertos | sum: "total" }}.
    ## {{ "Por canal" }}
    {% for pedido in records.pedido %}{% if pedido.canal == "balcao" and pedido.paes > 10 %}
    - {{ pedido.code }}: {{ pedido.canal }}, {{ pedido.paes }}, {{ pedido.pago }}, {{ pedido.entrega | default: "sem data" }}
    {% elsif pedido.falta != nil %}
    - falta {{ pedido.falta }}
    {% else %}
    - {{ pedido.recado }}
    {% endif %}{% endfor %}
  LIQUID

  test "makes a document of the records: sections, a table, items, and each value as he writes it" do
    document = document_of(ORDERS, { "cliente" => "marina-demo", "total" => "1234.50", "pago" => false, "canal" => "balcao", "paes" => 12 },
      { "cliente" => "sonia-demo", "total" => "9.90", "pago" => false, "entrega" => "2026-12-24" }, { "cliente" => "caio-demo", "pago" => true }, { "cliente" => "Você", "total" => "3.00", "pago" => false })

    assert_equal "Resumo", document.title
    assert_equal "Montado com um modelo da extensão “Demo pedidos_demo”, que não é do Brain.", document.intro
    assert_equal [ "Resumo", "Em aberto", "Por canal" ], document.sections.map(&:heading)
    first, open, channels = document.sections.map(&:blocks)
    assert_equal [ "Pedidos até #{Current.today.strftime("%d/%m/%Y")}: 4." ], first.map(&:text)
    assert_equal [ [ "Cliente", "Total", "Estado" ], [ [ "Você", "3,00", "Recebido" ], [ "sonia-demo", "9,90", "Recebido" ] ] ], [ open.first.columns, open.first.rows ]
    assert_equal "Somam 1.247,40.", open.last.text
    assert_equal [ "marina-demo: Balcao, 12, não, sem data", "falta 9,90", "falta 0,00", "falta 3,00" ], channels.sole.items
    assert_equal [ [ "PED-0001", "marina-demo" ] ], document.sources.map { [ it.code, it.title ] }, "a code is written among the sources, and its title in the text"
  end

  # Every place a record's text or the package's own can be, against what Markdown and HTML would read as theirs.
  test "keeps every text as text in both files, wherever it is and whoever wrote it" do
    hostile = [ "<script>alert(1)</script>", "![x](https://mau.example/x.png)", "[clique](javascript:alert(1))", "| a | b |", "# Título", "- item\n- outro", "a\n\n## Seção falsa\n\n| c |", "&lt;b&gt;", "```\ncerca", "{{ today }}{% if %}", "</script><img src=x onerror=alert(1)>", "\u0001" + "0\u0002" ]
    template = "{% for p in records.pedido %}\n## {{ p.recado }}\n- {{ p.recado }}\n\n| {{ p.recado }} | ok |\n| ok | {{ p.recado }} |\n\n{{ p.recado }}\n{% endfor %}\n## <b>negrito</b> [x](https://mau.example)\n<img src=x onerror=alert(1)>\n"
    files = document_of(template, *hostile.map { { "cliente" => "marina-demo", "recado" => it } }).files
    page, markdown = Nokogiri::HTML5(files["html"]), files["md"]

    assert_equal [ 2, 0, 0 ], [ page.css("script").size, page.css("main img, main a, main b").size, page.css("[onerror]").size ]
    assert_equal hostile.size + 1, page.css("section h2").size
    assert_equal hostile.size, page.css("table").size
    assert_equal [ 2 ], page.css("table tr").group_by { it.ancestors("table").first }.values.map(&:size).uniq
    assert_no_match(/(?<!\\)<(?!!)/, markdown, "no tag")
    assert_no_match(/(?<!\\)\]\(/, markdown, "no link and no image")
    assert_equal hostile.size + 1, markdown.lines.grep(/\A## /).size, "no heading of a value's"
    assert_equal [ 3 ], markdown.lines.grep(/\A\|/).map { it.scan(/(?<!\\)\|/).size }.uniq, "no cell of a value's"
    assert_empty markdown.lines.grep(/\A(?:```|# (?!Resumo))/)
    assert_includes page.css("li").map(&:text), "{{ today }}{% if %}"
    assert_equal [ "0" ] * 3, page.css("section")[hostile.size - 1].css("li, th:first-child, p").map(&:text), "a value that looks like a mark is what it says, and never another value"
  end

  test "sees nothing but plain values" do
    seen = nil
    template = template_of("{% assign todos = records.pedido %}{{ todos | size }}")
    with_orders({ "cliente" => "marina-demo", "total" => "4.00" }, templates: { "resumo" => ORDERS }) do
      values = Brain::Extensions::Declarative::Template::Values.new(Limits.new)
      seen = values.records(order_type)
    end

    assert_equal %w[ atrasado canal cliente code entrega falta paes pago recado state tarefa total ], seen.sole.keys.sort
    assert_empty seen.sole.values.map(&:class) - [ String, BigDecimal, NilClass, FalseClass, Brain::Extensions::Declarative::Template::Values::Code, Brain::Extensions::Declarative::Template::Values::Name ]
    assert_equal "pedidos_demo_resumo", template.key
  end

  FAULTS = {
    "a tag that reads another file" => [ "{% include 'x' %}", "{% render 'x' %}", "{% layout 'x' %}" ],
    "a tag that is not of the list" => [ "{% raw %}x{% endraw %}", "{% capture x %}a{% endcapture %}", "{% increment x %}", "{% cycle 'a' %}", "{% tablerow x in records.pedido %}{% endtablerow %}", "{% case today %}{% endcase %}", "{% echo today %}",
      "{% liquid\nassign x = 1 %}", "{% # nota %}", "{% break %}", "{% pedido %}" ],
    "a filter that is not of the list" => [ "{{ today | date: '%Y' }}", "{{ records.pedido | map: 'cliente' }}", "{{ 'a' | append: 'b' }}", "{{ 'a' | escape }}", "{{ 'a' | raw }}", "{{ 'a' | send: 'exit' }}", "{{ 'a' | instance_eval: 'exit' }}" ],
    "a name that is not there" => [ "{{ cliente }}", "{{ records.bolo }}", "{{ records.pedido.first }}", "{{ self }}", "{{ today.year }}", "{{ records }}", "{{ records.pedido }}", "{{ records['pedido'][0] }}", "{{ records[today] }}", "{% for p in records.pedido %}{{ p.sumido }}{% endfor %}",
      "{% for p in records.pedido %}{{ p }}{% endfor %}", "{% for p in records.pedido %}{{ p.cliente.size }}{% endfor %}", "{% for p in records.pedido %}{{ forloop.index }}{% endfor %}", "{% for p in records.pedido %}{% endfor %}{{ p.cliente }}" ],
    "a filter on what it does not take" => [ "{{ records.pedido | sum: 'cliente' }}", "{{ records.pedido | sort: 'sumido' }}", "{{ records.pedido | where: 'cliente' }}", "{{ records.pedido | where: 'state', 'assado' }}", "{{ today | size }}", "{{ records.pedido | size: 1 }}", "{{ today | default: 1 }}", "{{ today | default: 'x', allow_false: true }}" ],
    "a question of two kinds" => [ "{% if today > 'ontem' %}x{% endif %}", "{% if records.pedido %}x{% endif %}", "{% for p in records.pedido %}{% if p.state == 'assado' %}x{% endif %}{% endfor %}", "{% for p in records.pedido %}{% if p.cliente > 'a' %}x{% endif %}{% endfor %}",
      "{% if today contains '2' %}x{% endif %}", "{% if today <> nil %}x{% endif %}", "{% if today == blank %}x{% endif %}", "{% for p in records.pedido %}{% if p.total > 1.5 %}x{% endif %}{% endfor %}" ],
    "a loop or an assign that would grow" => [ "{% for i in (1..1000000000) %}x{% endfor %}", "{% for i in today %}x{% endfor %}", "{% for p in records.pedido offset: 1 %}{% endfor %}", "{% for p in records.pedido limit: 0 %}{% endfor %}", "{% for p in records.pedido %}{% assign x = p.cliente %}{% endfor %}", "{% if true %}{% assign x = 1 %}{% endif %}",
      "{% assign x = 1 %}{% assign x = 2 %}", "{% assign today = 1 %}", "{% for today in records.pedido %}{% endfor %}", "{% assign forloop = 1 %}" ],
    "what does not read" => [ "{{ today", "{% if today %}x", "{% endif %}", "{{ }}", "{{ today today }}", "{% if %}x{% endif %}", "{{ #{"records[" * 1_500} }}", "#{"{% if true %}" * 60}#{"{% endif %}" * 60}", "#{"{% if true %}" * 12}x#{"{% endif %}" * 12}" ]
  }.freeze

  test "refuses as it loads whatever is not of the language, with the file and the line" do
    FAULTS.each do |why, sources|
      sources.each do |source|
        error = assert_raises(Brain::Extensions::Refused, "#{why}: #{source.first(80)}") { template_of("Pedidos\n\n#{source}\n") }
        assert_equal :package_template, error.reason, source.first(80)
        assert_match(/\AO modelo “templates\/resumo\.liquid” para na linha \d+, em “[^“”]+”/, error.message)
        assert_includes error.message, "linha 3," unless source.include?("\n") || source.exclude?("%}") || why == "what does not read"
        assert_no_match(/translation missing|Liquid/, error.message)
      end
    end
    assert_refusal "linha 3, em “sumido”", "{% if today != nil %}\nx\n{% elsif sumido %}\n{% endif %}"
    assert_refusal "linha 4, em “{% elsif today today %}”", "\n{% if today != nil %}\nx\n{% elsif today today %}\n{% endif %}"
    assert_refusal "linha 2, em “date \#{Y”", "\n{{ today | date: '\#{Y' }}"
  end

  test "refuses files that are not what the manifest lists, one too long, one with something hidden, and too many" do
    { "not listed" => { manifest: { "declarative" => { "records" => %w[ pedido ], "commands" => COMMANDS.keys } } }, "not there" => { templates: {}, manifest: { "declarative" => { "records" => %w[ pedido ], "commands" => COMMANDS.keys, "templates" => %w[ resumo ] } } } }
      .each { |why, given| assert_reason(:package_templates_differ, why, templates: { "resumo" => "x" }, **given) }
    assert_reason(:package_file_too_big, "too long", templates: { "resumo" => "x" * 17.kilobytes })
    assert_reason(:package_hidden, "hidden", templates: { "resumo" => "x\u200B" })
    assert_reason(:package_hidden, "a mark of Brain's", templates: { "resumo" => "\u00010\u0002" })
    assert_reason(:package_declarative, "too many", templates: (1..9).to_h { [ "m#{it}", "x" ] })
    assert_reason(:package_part, "no word for it", templates: { "resumo" => "x" }, labels: labels_of("pedidos_demo", RECORDS).deep_merge("pedidos_demo" => { "templates" => {} }))
  end

  test "ends, whatever it is asked to do, and says so in his words" do
    rows = Array.new(60) { { "cliente" => "marina-demo", "recado" => "x" * 400 } }
    nested = ->(depth, body) { "#{Array.new(depth) { "{% for p#{it} in records.pedido %}" }.join}#{body}#{"{% endfor %}" * depth}" }
    { "loops with nothing in them" => nested.(6, ""), "loops with a comment" => nested.(6, "{% comment %}x{% endcomment %}"), "too much of a value" => nested.(2, "{{ p0.recado }}"), "too much of its own" => nested.(2, "x" * 500), "filters over all, in a loop" => nested.(3, "{{ records.pedido | sort: 'cliente' | size }}") }.each do |why, source|
      error = assert_raises(Brain::Extensions::Refused, why) { document_of(source, *rows) }
      assert_equal "O modelo “Resumo”, da extensão pedidos_demo, passa do que o Brain monta de uma vez: tempo, tamanho ou registros demais. Nada foi exportado.", error.message
    end

    { SECONDS: -1, RECORDS: 59, RECORDS_BYTES: 1_000 }.each do |limit, value|
      with_limit(limit, value) { assert_raises(Brain::Extensions::Refused, limit.to_s) { document_of("{{ records.pedido | size }}", *rows) } }
    end
    # The clock would stop these too, some seconds later: each turn of a loop and each record a filter goes over is a step.
    [ nested.(3, ""), nested.(2, "{{ records.pedido | size }}") ].each do |source|
      with_limit(:STEPS, 10_000) { with_limit(:SECONDS, 60) { assert_raises(Brain::Extensions::Refused, source) { document_of(source, *rows) } } }
    end
    assert_equal "60", document_of("{{ records.pedido | size }}", *rows).sections.sole.blocks.sole.text
  end

  # What is made after the render has a count too, and the clock is out of the way: a table is as wide as its first row, however
  # short the others are, and a code's place is taken by a title.
  test "counts the parts of the document, the cells it fills in and the titles that take a code's place" do
    header, row = "|#{"c|" * 40}\n", "|x|\n"
    with_limit(:SECONDS, 600) do
      with_limit(:PARTS, 1_000) do
        assert_equal 24, document_of(header + row * 24).sections.sole.blocks.sole.rows.size, "25 lines of 40 cells"
        { "cells" => header + row * 25, "items" => "- x\n" * 1_001, "headings" => "## x\n" * 1_001, "paragraphs" => "x\n\n" * 1_001 }.each { |why, source| assert_too_much(why, source) }
        [ "\n", "\r\n", "\u0085", "\u2028", "\u2029" ].each { |line| assert_too_much("lines of a value, #{line.dump}", "{% for p in records.pedido %}{{ p.recado }}{% endfor %}", *Array.new(10) { { "cliente" => "x", "recado" => "x#{line}" * 120 } }) }
      end
      assert_equal 50, document_of("|#{"c|" * 50}\n").sections.sole.blocks.sole.columns.size
      assert_too_much "columns", "|#{"c|" * 51}\n"
      { "PED" => true, "ped" => true, "PED\u200B" => true, "TASK" => false }.each do |prefix, source|
        with_orders({ "cliente" => "m" * 80 }, templates: { "resumo" => "{% for p in records.pedido %}{{ p.code }} {{ p.recado }}{% endfor %}" }) do
          order = ExtensionRecord.sole
          order.update_columns(document: order.document.merge("recado" => "#{prefix}-#{order.code.delete_prefix("PED-")} " * 40))
          with_limit(:BYTES, 3_000) { source ? assert_raises(Brain::Extensions::Refused, prefix.dump) { template.call } : template.call }
        end
      end
    end
  end

  test "counts the records of all the types together" do
    with_orders({ "cliente" => "marina-demo" }, { "cliente" => "caio-demo" }) do
      rows = ExtensionRecord.of(order_type)
      { RECORDS: 3, RECORDS_BYTES: rows.sum { it.document.to_json.bytesize } * 3 / 2 }.each do |limit, value|
        with_limit(limit, value) { Limits.new.then { |limits| limits.read(rows); assert_raises(Liquid::MemoryError, limit.to_s) { limits.read(rows) } } }
      end
    end
  end

  test "has no value for what a record kept and today's field refuses, and goes on" do
    document = with_orders({ "cliente" => "marina-demo", "paes" => 3 }, templates: { "resumo" => "- {% for p in records.pedido %}{{ p.paes | default: 'nada' }} {{ p.canal }}{{ p.falta }}{% endfor %}" }) do
      ExtensionRecord.sole.update_columns(document: { "cliente" => 7, "paes" => "três", "canal" => "sumido", "total" => "x", "outro" => { "a" => 1 } })
      order_type && template.call
    end
    assert_equal [ "nada" ], document.sections.sole.blocks.sole.items
  end

  private
    def template = Brain::Extensions.registry.packages.fetch("pedidos_demo").templates.first

    def read(dir) = Brain::Extensions::Declarative::Package.read(dir, reserved: Brain::Extensions::Declarative::Reserved.new(Brain::Extensions.registry))
    def template_of(source) = read(write_records(templates: { "resumo" => source })).templates.sole

    def with_orders(*rows, **package)
      write_records(**package)
      with_packages do |registry|
        assert_empty registry.broken
        turn_on_package
        ExtensionRecord.where(record_type: "pedido").delete_all
        acting_as(:owner) { rows.each { add_order(it) } }
        yield
      end
    end

    def document_of(source, *rows) = with_orders(*rows, templates: { "resumo" => source }) { template.call }

    def assert_too_much(why, source, *rows) = assert_equal(:template_limits, assert_raises(Brain::Extensions::Refused, why) { document_of(source, *rows) }.reason, why)
    def assert_refusal(words, source) = assert_includes(assert_raises(Brain::Extensions::Refused) { template_of(source) }.message, words)
    def assert_reason(reason, why, **package) = assert_equal(reason, assert_raises(Brain::Extensions::Refused, why) { read(write_records(**package)) }.reason, why)

    def with_limit(name, value)
      before = Limits.const_get(name)
      Limits.send(:remove_const, name)
      Limits.const_set(name, value)
      yield
    ensure
      Limits.send(:remove_const, name)
      Limits.const_set(name, before)
    end
end
