require "test_helper"

class Brain::Commands::DeclarationTest < ActiveSupport::TestCase
  test "builds the JSON Schema from the type map, strict, with what is required" do
    declaration = build(params: { title: { type: :string, required: true }, count: :integer, on: :date, tags: :strings, level: { type: :string, enum: %i[ a b ] } })

    assert_equal(
      { "type" => "object", "required" => %w[ title ], "additionalProperties" => false, "properties" => {
        "title" => { "type" => "string", "maxLength" => 10_000 }, "count" => { "type" => "integer" }, "on" => { "type" => "string", "format" => "date" },
        "tags" => { "type" => "array", "maxItems" => 200, "items" => { "type" => "string", "maxLength" => 10_000 } }, "level" => { "type" => "string", "maxLength" => 10_000, "enum" => %w[ a b ] }
      } }, declaration.schema)
    assert JSONSchemer.valid_schema?(declaration.schema)
  end

  test "asks the scope the kind needs: read to read, write to change" do
    assert_equal "read", build.required_scope
    assert_equal "write", build(kind: :fact, irreversible: true).required_scope
  end

  test "refuses a declaration that is not whole" do
    [ { name: "tasks" }, { name: "Tasks.close" }, { kind: :bake }, { gate: :ask }, { params: { a: :decimal } },
      { kind: :read, irreversible: true }, { kind: :fact }, { kind: :fact, inverse: "a.b", irreversible: true },
      { ui: "porque sim" }, { ui: nil }, { example: nil } ].each do |wrong|
      assert_raises(ArgumentError, wrong.inspect) { build(**wrong) }
    end
  end

  test "lets a text param set its own length" do
    assert_equal 80, build(params: { title: { type: :string, max: 80 } }).schema.dig("properties", "title", "maxLength")
  end

  test "lets a list cap how many items it holds, and only a list" do
    schema = build(params: { tags: { type: :strings, max_items: 3 }, title: { type: :string, max_items: 3 } }).schema

    assert_equal 3, schema.dig("properties", "tags", "maxItems")
    assert_not schema.dig("properties", "title").key?("maxItems")
    assert JSONSchemer.valid_schema?(schema)
    assert_not JSONSchemer.schema(schema).valid?({ "tags" => %w[ a b c d ] })
  end

  test "judges each object of a list by the fields it declares, in the same type map" do
    schema = build(params: { facts: { type: :objects, max_items: 2, fields: { command: { type: :string, required: true, enum: %w[ a.b ] }, params: :object } } }).schema

    assert_equal(
      { "type" => "array", "maxItems" => 2, "items" => { "type" => "object", "required" => %w[ command ], "additionalProperties" => false,
        "properties" => { "command" => { "type" => "string", "maxLength" => 10_000, "enum" => %w[ a.b ] }, "params" => { "type" => "object" } } } },
      schema.dig("properties", "facts"))
    assert JSONSchemer.valid_schema?(schema)
    assert JSONSchemer.schema(schema).valid?({ "facts" => [ { "command" => "a.b", "params" => { "x" => 1 } } ] })
    [ [ {} ], [ { "command" => "c.d" } ], [ { "command" => "a.b", "extra" => 1 } ], [ { "command" => "a.b" } ] * 3 ].each do |facts|
      assert_not JSONSchemer.schema(schema).valid?({ "facts" => facts }), facts.inspect
    end
    assert_raises(ArgumentError) { build(params: { facts: :objects }) }
    assert_raises(ArgumentError) { build(params: { title: { type: :string, fields: { a: :string } } }) }
  end

  test "takes the reasons for no inverse and no control from the locale" do
    assert_equal I18n.t("commands.irreversible.probes.create"), build(name: "probes.create", kind: :fact, irreversible: true).irreversible_reason
    assert_equal I18n.t("commands.no_ui.commands.list"), build(name: "commands.list", ui: false).ui_note
    assert_equal true, build.ui_note
    assert_nil build.irreversible_reason
  end

  test "words the summary from the locale" do
    assert_equal I18n.t("commands.summaries.probes.list"), build(name: "probes.list").summary
  end

  private
    def build(name: "probes.list", kind: :read, ui: true, **options)
      Brain::Commands::Declaration.build(name, controller_path: "command_probes", action: :index, kind:, example: {}, ui:, **options)
    end
end
