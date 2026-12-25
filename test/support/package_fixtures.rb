# Packages of declarative extensions in tests (N-03, spec/11 §7, P7-01b), written in a temporary folder of the test's own,
# never the owner's data folder. The sample is the bakery's orders (`pedidos_demo`).
module PackageFixtures
  extend ActiveSupport::Concern

  included do
    setup do
      # The reader judges modes (Declarative.own?), whatever the umask of the machine running the suite.
      @package_umask = File.umask(0o022)
      @packages = Pathname(File.realpath(Dir.mktmpdir("brain-packages")))
    end

    teardown do
      File.umask(@package_umask)
      Brain::Extensions::Declarative.root = nil
      FileUtils.chmod_R("u+rwX", @packages) if @packages.exist?
      FileUtils.rm_rf(@packages)
    end
  end

  # A sound package with one skill, `name.delete("_")`; `manifest` changes the manifest's fields, and `files` adds or
  # replaces files by their path.
  def write_package(name = "pedidos_demo", manifest: {}, files: {}, skill: name.delete("_"), body: "Leia os pedidos da padaria e diga o que falta entregar.")
    document = { "name" => name, "version" => "1.0.0", "requires_brain" => ">=3.0 <4", "title" => "Demo #{name}",
      "summary" => "Os pedidos da padaria.", "declarative" => { "skills" => [ skill ].compact } }.merge(manifest)
    texts = { "extension.yml" => document.to_yaml }
    texts["mcp/prompts/#{skill}.md"] = skill_text(skill, body:) if skill

    texts.merge(files).each do |path, text|
      file = @packages.join(name, path)
      file.dirname.mkpath
      file.binwrite(text)
    end
    @packages.join(name)
  end

  def skill_text(name, body:, description: "Confere os pedidos da padaria")
    "---\nname: #{name}\ndescription: #{description}\n---\n\n#{body}\n"
  end

  # Turns one on as he does in Extensões: in person, with what the dialog showed him of its skills and its chain's.
  def turn_on_package(name = "pedidos_demo")
    acting_as(:owner) { Extension.turn_on(name, skills: Extension::Activation.new(name).skills.map(&:token)) }
  end

  # The registry this process has, read again with the test's packages in it; what was there comes back at the end.
  def with_packages
    previous = Brain::Extensions.registry
    Brain::Extensions::Declarative.root = @packages
    Brain::Extensions.registry = Brain::Extensions::Registry.new.tap do |registry|
      Brain::Extensions::Loader.new(registry).load(Rails.root.join(Brain::Extensions::OFFICIAL))
      Brain::Extensions::Declarative.register(registry)
    end
    yield Brain::Extensions.registry
  ensure
    Brain::Extensions.registry = previous
  end
end
