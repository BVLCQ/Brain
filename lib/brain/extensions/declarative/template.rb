require "liquid"

module Brain
  module Extensions
    module Declarative
      # A template a package brings (`templates/<name>.liquid`, ADR-0030 item 18), and the kind of export made of it. A stranger
      # wrote it, and an agent or a stranger wrote the records it prints, so neither is markup: the lines of the template say
      # which parts the document has (Lines), each value takes its place inside one of them, and the Core's two renderers escape
      # both (Export::Markdown, Export::Page). It is read and judged whole as the package loads (Grammar).
      class Template
        FOLDER = "templates/"
        EXTENSION = ".liquid"
        MAX_TEMPLATES = 8
        MAX_BYTES = 16.kilobytes

        attr_reader :name, :extension
        # The package's word for it, once it was judged.
        attr_accessor :label

        def self.file(name) = "#{FOLDER}#{name}#{EXTENSION}"

        # `read_from` is what the package's files said of it and of its records.
        def initialize(name, source, extension:, types:, read_from: nil)
          @name, @extension, @read_from = name, extension, read_from
          @grammar = Grammar.new(source, file: self.class.file(name), types:)
        end

        # The name of its kind of export. Two packages may come to the same one, and the loader keeps the first (Loader#clash).
        def key = "#{extension}_#{name}"

        def register(points)
          title = I18n.t("extension_records.template.title", label:, extension: points.manifest.title)
          I18n.backend.store_translations(I18n.default_locale, extension_packages: { extension.to_sym => { exports: { name.to_sym => title } } })
          points.export_kind(key, label: "extension_packages.#{extension}.exports.#{name}", build: self)
        end

        # The document of the records as they are now.
        def call
          limited do |limits|
            values = Values.new(limits)
            text = render(values, limits)

            Exports.document(title: label, intro: I18n.t("extension_records.template.intro", extension: Extensions.registry.manifest(extension).title),
              sections: Lines.new(text, values, limits).sections(label), sources: values.sources)
          end
        end

        # The digest of what the document is made from, but the day: the template with its words, and the records it reads. An
        # export keeps it, so whether they changed since is told without a render (Export::Drive#changed?).
        def basis
          limited do |limits|
            records = @grammar.reads.sort_by(&:name).map do |type|
              rows = ::ExtensionRecord.of(type).order(:id)
              limits.read(rows)
              [ type.name, rows.pluck(:code, :state, :document) ]
            end

            Digest::SHA256.hexdigest(JSON.generate([ @read_from, Extensions.registry.manifest(extension).title, ::Approval.canonical(records) ]))
          end
        end

        private
          def limited
            yield Limits.new
          rescue Liquid::MemoryError
            raise Refused.new(:template_limits, field: "kind", label:, extension:)
          end

          def render(values, limits)
            scope = { "records" => @grammar.reads.to_h { [ it.name, values.records(it) ] }, "today" => ::Current.today }
            context = Liquid::Context.build(environment: Grammar::ENVIRONMENT, outer_scope: scope, rethrow_errors: true, resource_limits: limits) do |context|
              context.strict_variables = context.strict_filters = true
              context.global_filter = values.method(:place)
            end

            @grammar.root.render_to_output_buffer(context, +"")
          end
      end
    end
  end
end
