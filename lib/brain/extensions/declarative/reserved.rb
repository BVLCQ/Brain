module Brain
  module Extensions
    module Declarative
      # What a package may not be called, nor its skills, records or code prefixes (R13): whatever is Brain's already. It is
      # asked while the package is judged, before anything of it is registered, so a clash leaves the package out with a
      # reason in plain words instead of an error halfway through its registration.
      class Reserved
        # Names of what is his that no constant nor text of the Core's goes by.
        HIS = %w[ credentials tokens transcript ].freeze

        def initialize(registry)
          @registry = registry
        end

        # The name of an extension that is loaded, or of a native one in its folder, loaded or not; an area of the Core's
        # commands or tools, whose names the package's own would take; a constant of the Core's (`task`); the root of a
        # family of the Core's texts (`tasks`); an address of the Core's (`tarefas`), under which its commands would be.
        def name?(name) = extension?(name) || cores?(name) || addressed?(name)

        # Whether what goes by the name is the Core's, and no extension's.
        def core?(name) = !extension?(name) && cores?(name)

        # An address of the Core's or of another extension's page or commands: the page of a package, or its commands, would be under it.
        def address?(address) = extension?(address) || Nav.core_path?("/#{address}") || addressed?(address)

        # The title of an extension that came with Brain, or of a native one, by its letters and digits alone: a card with
        # a hyphen, a space or an accent more would pass for it.
        def title?(title)
          titles.include?(letters(title))
        end

        def skill?(name)
          !SkillPack.find(name).nil? || @registry.entries(:skill).any? { it.key == name }
        end

        # A code prefix the Core numbers in, or an extension that came with Brain, or a native one.
        def prefix?(prefix) = !@registry.prefix_owner(prefix).nil?

        def record?(name) = @registry.entries(:record_type).any? { it.key == name }

        private
          def extension?(name) = !@registry.manifest(name).nil? || native?(name)

          def cores?(name)
            HIS.include?(name) || Points::CORE_COMMAND_AREAS.include?(name) || Points::CORE_TOOL_AREAS.include?(name) ||
              constants.include?(name.camelize) || I18n.exists?(name, I18n.default_locale) || worded?(name) || Nav.core_path?("/#{name}")
          end

          # What the Core says in every form stands beside the forms of each package (`forms.now`), whose words would take its place. A
          # package read before in this process left its own there, and its name with them.
          def worded?(name) = I18n.exists?("forms.#{name}", I18n.default_locale) && !I18n.exists?("extension_packages.#{name}", I18n.default_locale)

          # An address that the page or a command of an extension has.
          def addressed?(address) = %i[ page command ].any? { |point| @registry.entries(point).any? { it.attributes[:path].to_s.split("/").second == address } }

          def native?(name) = File.symlink?(NativeExtensions.root.join(name)) || NativeExtensions.root.join(name).exist?

          def constants = @constants ||= ::Rails.autoloaders.main.all_expected_cpaths.values.to_set

          def titles = @titles ||= @registry.manifests.map { letters(it.title || it.name) }.to_set

          def letters(title) = ::Folding.fold(title).gsub(/[^\p{L}\p{N}]/, "")
      end
    end
  end
end
