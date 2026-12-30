require "test_helper"

# None of his words reaches the log by a param of a command, whoever declares it next (Brain::Commands::Logged, spec/01 §8): every
# command of the catalog is read, so a new one is held with nothing written here, and one of tomorrow is filtered by itself.
class LogWordsStaticTest < ActiveSupport::TestCase
  HIS = "Ligar para a zuleica-demo".freeze

  test "keeps every text a command takes out of the log, and what is a code, a date, a number or a closed choice in it" do
    declarations = Brain::Commands::Catalog.declarations
    filter = ActiveSupport::ParameterFilter.new(Rails.application.env_config["action_dispatch.parameter_filter"])
    kept = Hash.new { |all, name| all[name] = [] }

    declarations.flat_map { |declaration| leaves(declaration.params) }.each do |name, spec|
      text = spec[:type].in?(%i[ string strings secret object ]) && !spec[:enum] && !spec[:code]
      # A phone, a birthday and a word alone are his too, in a param that is a text.
      [ HIS, "Zuleica", "zuleica-demo@example.com", *([ "9" * 11, "42", "1990-04-12" ] if text) ].each do |value|
        logged = filter.filter(name => value, "#{name}[]" => value, "scope" => { name => [ value ] })
        kept[name] << value if logged.to_s.include?(value)
      end
    end

    assert_operator declarations.size, :>, 100
    assert_empty kept
  end

  test "says that a param is a code only when it is no field of text and no person" do
    declarations = Brain::Commands::Catalog.declarations
    coded = declarations.flat_map { |declaration| leaves(declaration.params).select { |_, spec| spec[:code] }.map { |name, spec| [ "#{declaration.name} #{name}", spec ] } }

    assert_operator coded.size, :>, 20
    assert_empty coded.select { |_, spec| spec[:input] == :textarea || spec[:source] == :people || spec[:type] == :secret }.map(&:first)
  end

  # A name that one command takes a text by is filtered for all: a package's `code`, declared as one, would take every code out.
  test "keeps a record's code under the names every command asks for it by, a package's among them" do
    extensions = Brain::Extensions.registry.entries(:command).filter_map { it.attributes[:params] }
    packages = Brain::Extensions.registry.package("reports").commands.map { it.send(:params) }
    taken = (extensions + packages + Brain::Commands::Catalog.declarations.map(&:params)).flat_map { |params| leaves(params.transform_values { it.is_a?(Hash) ? it : { type: it } }) }

    %i[ code after plan projeto project goal original ].each do |name|
      specs = taken.filter_map { |param, spec| spec if param.to_sym == name }
      assert_predicate specs, :any?, name
      assert_empty specs.reject { it[:code] }, name
    end
  end

  private
    def leaves(params) = params.flat_map { |name, spec| spec[:fields] ? leaves(spec[:fields]) : [ [ name, spec ] ] }
end
