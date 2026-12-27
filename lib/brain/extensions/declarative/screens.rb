module Brain
  module Extensions
    module Declarative
      # The screens of a package, `screens.yml` (P7-01f, ADR-0030 items 20 to 22): a board of one type of record by its states, the
      # detail of a record and the forms. The package says what goes where, by the names of its own fields and commands; every
      # part it names is one of Brain's, drawn by the Core's views, and no word of a package is markup, an address or a selector.
      #
      # It is also what the Core calls for the page (`call`): the board, or one of its records by its code.
      class Screens
        include Part

        FILE = "screens.yml"
        KINDS = %w[ board detail form ].freeze
        # Those spec/11 §7 has and nothing draws yet: a package that names one is refused by its name.
        LATER = %w[ list timeline matrix ].freeze
        TEMPLATE = "extension_pages/declarative/page"
        MAX_TEXTS = 3
        MAX_CHIPS = 4
        MAX_MARKS = 3

        # `type` is the one the board is of. `beside` stands beside a card's code, `texts` under its title and `chips` at its foot; `order` is
        # the date the cards are in order of. `fields` are the detail's, `marks` its commands that say yes to one field, and `create`
        # and `edit` the commands of the two forms.
        attr_reader :type, :beside, :texts, :chips, :order, :fields, :marks, :create, :edit

        def initialize(document, types:, commands:)
          @commands = commands
          board = mapping(document["board"], [ "board" ], known: %w[ record beside texts chips order ])
          @type = types.find { it.name == board["record"] && it.moves } || refuse_at(%w[ board record ])
          @beside = one(board, "board", "beside", shown)
          @texts = some(board, "board", "texts", shown - [ type.title ], max: MAX_TEXTS)
          @chips = some(board, "board", "chips", yes_or_no + type.fields.values.select { it.type == "choice" }.map(&:name), max: MAX_CHIPS)
          @order = one(board, "board", "order", type.fields.values.select { it.type == "date" }.map(&:name))

          detail = mapping(document["detail"], [ "detail" ], known: %w[ fields marks ])
          @fields = detail.key?("fields") ? some(detail, "detail", "fields", shown, max: shown.size) : shown
          @marks = some(detail, "detail", "marks", own.select { marks?(it) }.map(&:name), max: MAX_MARKS).map { named_command(it) }.freeze

          form = document.key?("form") ? mapping(document["form"], [ "form" ], known: %w[ create edit ]) : {}
          @create, @edit = %w[ create edit ].zip(%w[ create revise ]).map do |key, act|
            one(form, "form", key, own.select { it.act == act }.map(&:name))&.then { named_command(it) }
          end
          refuse_at [ "form" ] if document.key?("form") && create.nil? && edit.nil?
          freeze
        end

        # The commands with a control on these screens. A move has one on the board and on the record's page while it is open.
        def commands = @commands.select { moves.include?(it) || it.equal?(create) || it.equal?(edit) || marks.include?(it) }

        # The moves of the type, by the state each goes from: in the package's own order, so each has the same key everywhere.
        def moves = own.select(&:move)

        def register(points)
          extension, title = type.extension, points.manifest.title
          I18n.backend.store_translations(I18n.default_locale, extension_packages: { extension.to_sym => { title: "“#{title}”" } })
          points.page(key = "pacote_#{extension}", path: "/#{extension}", title: "extension_packages.#{extension}.title", template: TEMPLATE, with: self)
          points.nav_item(key, label: "extension_packages.#{extension}.title", path: "/#{extension}")
        end

        def call(code)
          if code.nil?
            Board.new(self)
          elsif (record = ::ExtensionRecord.of(type).find_by(code: ::Codes.parse(code) || code))
            Card.new(record, self)
          end
        end

        private
          def own = @commands.select { it.type == type }
          def named_command(name) = own.find { it.name == name }
          def marks?(command) = command.act == "revise" && command.fields.one? && type.fields[command.fields.sole].type == "boolean"

          # What a screen may show of a record: its fields and what Brain works out, by name.
          def shown = type.fields.keys + type.computed.keys

          def yes_or_no
            type.fields.values.select { it.type == "boolean" }.map(&:name) + type.computed.values.select { it.type == "boolean" }.map(&:name)
          end

          def one(document, screen, key, known)
            document[key].tap { refuse_at [ screen, key ] if document.key?(key) && known.exclude?(it) }
          end

          def some(document, screen, key, known, max:)
            names = document.fetch(key, [])
            refuse_at [ screen, key ] unless names.is_a?(Array) && names.size <= max && names.uniq == names && (names - known).empty?
            names.dup.freeze
          end

          def file = FILE
      end
    end
  end
end
