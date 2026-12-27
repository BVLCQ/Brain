module Brain
  module Extensions
    module Declarative
      # A command a package declares in `commands.yml`: a name, one act of a closed list, and the type of record it acts on
      # (ADR-0030 item 13). Its class, its gate, its undo and its sentence are Brain's: the package says which act, never what
      # an act may do. The Core serves it as any extension's (Points#command), and this class answers it.
      class Command
        include Part

        # What each act is to the command layer. `takes` are its params beside the fields.
        ACTS = {
          "create" => { kind: "fact", inverse: "events.undo", attended: true, owner_word: :guarded },
          "revise" => { kind: "fact", inverse: "events.undo", attended: true, owner_word: :guarded },
          "move" => { kind: "fact", inverse: "events.undo", attended: true, owner_word: :guarded },
          "show" => { kind: "read" },
          "list" => { kind: "read" }
        }.freeze
        FILE = "commands.yml"
        KEYS = %w[ act record fields move ].freeze
        MAX_COMMANDS = 40
        PAGE = 50
        # And how much of the records a list answers at once: one record may have 40 fields of 10,000 characters.
        PAGE_BYTES = 256.kilobytes
        CODE = { code: { type: :string, required: true, max: Field::LINK_MAX, input: :hidden } }.freeze
        REASON = { reason: { type: :string, max: 500 } }.freeze

        class << self
          # What the Core calls for the command running now, with nothing given when a routine runs it.
          def call(params = {})
            entry = Extensions.registry.command(::Current.command)
            of(entry).run(params)
          end

          # The command of a package an entry of the registry is; nil for one of an extension with code.
          def of(entry) = Extensions.registry.packages[entry.extension]&.commands&.find { it.key == entry.key }
        end

        attr_reader :name, :act, :type, :fields, :move

        def initialize(name, declared, types:)
          @name = name
          declared = mapping(declared, [ name ], known: KEYS)
          refuse_at [ name ] if name == BrainMcp::Group::DESCRIBE
          @act = declared["act"]
          refuse_at [ name, "act" ] unless ACTS.key?(act)
          @type = types.find { it.name == declared["record"] } || refuse_at([ name, "record" ])
          @fields = fields_of(declared, [ name, "fields" ])
          @move = type.moves&.[](declared["move"])
          refuse_at [ name, "move" ] if (act == "move") != declared.key?("move") || (act == "move" && move.nil?)
          freeze
        end

        def key = "#{type.extension}.#{name}"
        def path = "/#{type.extension}/#{name}"

        # Whether Brain may run it with nobody there: it needs nothing said, and it only reads or is of the class that needs no yes.
        def alone? = ACTS.fetch(act)[:kind].in?(%w[ read autonomous ]) && params.none? { |_, param| param[:required] }

        # `shown` says whether the package's screens have a control for it.
        def register(points, shown: false)
          I18n.backend.store_translations(I18n.default_locale, extension_packages: { type.extension.to_sym => { commands: { name.to_sym => summary } } },
            forms: { type.extension.to_sym => { name.to_sym => { **words, fields: labels } } })
          points.command(key, summary: "extension_packages.#{type.extension}.commands.#{name}", with: self.class.name, path:,
            params:, example:, ui: shown || "extension_records.no_page", **ACTS.fetch(act), **gate)
        end

        def run(params)
          provenance = params.slice("prov", "source").symbolize_keys

          case act
          when "create" then ::ExtensionRecord.add(type, params.slice(*fields), **provenance).reading
          when "revise" then revise(params, provenance)
          when "move" then record(params["code"]).tap { it.move(move.name, reason: params["reason"], **provenance) }.reading
          when "show" then record(params["code"]).reading
          else list(**params.slice("limit", "after").symbolize_keys)
          end
        end

        # What the form of a change opens with: the record's values, by the fields this command takes.
        def form_values(params) = record(params["code"]).then { { "code" => it.code, **it.fields.slice(*fields) } }

        private
          # A move with a gate is an owner act, and the Core asks for its reason as it does for its own commands' (Gateable).
          def gate
            move&.his? ? { kind: "owner_act", gate: move.reasoned? ? "reason" : "none" } : {}
          end

          # Those it takes, every one unless it says which. One that creates takes at least what a record cannot be without.
          def fields_of(declared, at)
            names = declared.fetch("fields", type.fields.keys)
            refuse_at at unless names.is_a?(Array) && names.any? && names.uniq == names && (names - type.fields.keys).empty?
            refuse_at at if declared.key?("fields") && !act.in?(%w[ create revise ])
            refuse_at at if act == "create" && (type.required - names).any?
            names
          end

          def params
            given = type.fields.slice(*fields).transform_values(&:param)

            case act
            when "create" then { **given.to_h { |name, param| [ name, param.merge(required: type.fields[name].required) ] }, **Commands::Declaration::PROVENANCE }
            when "revise" then { **CODE, **given, clear: { type: :strings, max: Field::LINK_MAX, max_items: RecordType::MAX_FIELDS, input: :none }, **Commands::Declaration::PROVENANCE }
            when "move" then { **CODE, **(move.his? ? {} : Commands::Declaration::PROVENANCE), **(move.reasoned? ? REASON : {}) }
            when "show" then CODE
            else { limit: { type: :integer, min: 1, max: PAGE }, after: CODE[:code].except(:required) }
            end
          end

          def example
            case act
            when "create" then type.fields.slice(*fields).transform_values(&:sample)
            when "list" then {}
            else { "code" => "#{type.prefix}-0001", "reason" => (I18n.t("extension_records.reason_example") if move&.reasoned?) }.compact
            end
          end

          def summary
            I18n.t(act, scope: "extension_records.commands", label: type.label, extension: type.extension, **(move ? { move: type.texts.dig("moves", move.name), state: type.state_label(move.to) } : {}))
          end

          # What the form and the toast say (Form::Definition): Brain's sentences, with the package's labels in quotation marks.
          def words
            return {} if act.in?(%w[ show list ])

            I18n.t("extension_records.forms.#{act}", deep_interpolation: true, code: "%{code}", label: type.label, state: (type.state_label(move.to) if move))
          end

          # A field and an option are named by the package, so its form says them in quotation marks, as the page does.
          def labels
            code = { code: { label: I18n.t("extension_records.record") } }
            fields.to_h do |name|
              [ name.to_sym, { label: quoted(type.texts.dig("fields", name)), options: type.texts.dig("options", name)&.transform_values { quoted(it) } }.compact ]
            end.merge(code)
          end

          def quoted(label) = ("“#{label}”" if label)

          def revise(params, provenance)
            clear = params.fetch("clear", [])
            raise Brain::Error::Usage.new(I18n.t("extension_records.clear_unknown", fields: fields.join(", ")), field: "clear") if (clear - fields).any?

            record = record(params["code"])
            changed = record.revise({ **params.slice(*fields), **clear.index_with(nil) }, taken: fields, **provenance)
            { **record.reading, "changed" => changed }
          end

          def record(code) = ::ExtensionRecord.of(type).find_by!(code: ::Codes.parse(code) || code)

          # A page at a time, in the order they were made, of `limit` records or as many as fit in PAGE_BYTES, one at least.
          # `more` says there are others, and `next` is the code to go on after.
          def list(limit: PAGE, after: nil)
            all = ::ExtensionRecord.of(type).order(:id)
            rest = after ? all.where(id: record(after).id.succ..) : all
            shown = rest.limit(limit).within(PAGE_BYTES).to_a
            more = shown.any? && rest.where(id: shown.last.id.succ..).exists?

            { "records" => ::ExtensionRecord.readings(shown), "total" => all.count, "more" => more, "next" => (shown.last.code if more) }
          end

          def file = FILE
      end
    end
  end
end
