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

        # `of` is the type of the package's page, whose open record a template may name (`record`), and `read_from` what the package's
        # files said of it and of its records.
        def initialize(name, source, extension:, types:, of: nil, official: false, read_from: nil)
          @name, @extension, @of, @official, @read_from = name, extension, of, official, read_from
          @grammar = Grammar.new(source, file: self.class.file(name), types:, of:)
        end

        # Whether it is of the one record he has open, and is exported by its code; else it is of the records there are.
        def one? = @grammar.one?

        # The code of the record it is of, from any form he writes it in; nil when there is none.
        def code_of(text) = ::ExtensionRecord.of(@of).find_by(code: ::Codes.parse(text))&.code

        # The name of its kind of export. Two packages may come to the same one, and the loader keeps the first (Loader#clash).
        def key = "#{extension}_#{name}"

        def register(points)
          title = @official ? label : I18n.t("extension_records.template.title", label:, extension: points.manifest.title)
          I18n.backend.store_translations(I18n.default_locale, extension_packages: { extension.to_sym => { exports: { name.to_sym => title } } })
          points.export_kind(key, label: "extension_packages.#{extension}.exports.#{name}", build: self)
        end

        # The document of the records as they are now, or of the one of the code: with what Brain read for that one, when its type is a
        # reading (Snapshot), after what the template says.
        def call(code = nil)
          limited do |limits|
            values = Values.new(limits)
            row = opened(code, limits)
            text = render(values, limits, row)
            read = ::Extension::Snapshot::Kept.new(row) if row&.snapshot

            Exports.document(title: row ? row.title : label, intro:, kept: read.present?,
              sections: [ *told(Lines.new(text, values, limits).sections(label), read), *read&.whole ], sources: [ *values.sources, *read&.sources ].uniq(&:code))
          end
        end

        # The digest of what the document is made from, but the day: the template with its words, and the records it reads. An
        # export keeps it, so whether they changed since is told without a render (Export::Drive#changed?).
        def basis(code = nil)
          limited do |limits|
            row = opened(code, limits)
            records = @grammar.reads.sort_by(&:name).map do |type|
              rows = ::ExtensionRecord.of(type).order(:id)
              limits.read(rows)
              [ type.name, rows.pluck(:code, :state, :document) ]
            end

            Digest::SHA256.hexdigest(JSON.generate([ @read_from, Extensions.registry.manifest(extension).title, ::Approval.canonical(records), *([ row.code, row.state, ::Approval.canonical(row.document) ] if row) ]))
          end
        end

        private
          def limited
            yield Limits.new
          rescue Liquid::MemoryError
            raise Refused.new(:template_limits, field: "kind", label:, extension:)
          end

          def opened(code, limits)
            limits.read(::ExtensionRecord.of(@of).where(code:)) if one?
            ::ExtensionRecord.of(@of).find_by!(code:) if one?
          end

          # Whose the template is, above all it says.
          def intro
            I18n.t("extension_records.template.intro", extension: Extensions.registry.manifest(extension).title) unless @official
          end

          # A stranger's sections in a document that has Brain's too: each has the package's name on it, since its heading may be any words,
          # those of Brain's among them.
          def told(sections, read)
            return sections if @official || read.nil?

            sections.map { it.with(heading: I18n.t("extension_records.template.part", heading: Gate::Line.theirs(it.heading), extension: Extensions.registry.manifest(extension).title)) }
          end

          def render(values, limits, row)
            scope = { "records" => @grammar.reads.to_h { [ it.name, values.records(it) ] }, "today" => ::Current.today, **({ "record" => values.record(row, @of) } if row).to_h }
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
