module Brain
  module Extensions
    module Declarative
      # The screens of a package, `screens.yml` (P7-01f and P7-01g, ADR-0030 items 20 to 22 and 25): what its page opens with, a board of one
      # type of record by its states, a timeline by one of its dates or a list; the detail of a record; the forms; and the pages of the Core that
      # offer one of its readings (P7-02c, item 70). The package says what goes where, by the names of its own fields and commands; every part it names is one of Brain's, drawn by the Core's views, and no
      # word of a package is markup, an address or a selector.
      #
      # It is also what the Core calls for the page (`call`): the board, a column of it whole or one of its records by its code; or the
      # timeline or the list, where a record opens in its own place.
      class Screens
        include Part

        FILE = "screens.yml"
        # What a page may open with, one of them, and the slots each has.
        OPENINGS = { "board" => %w[ record beside texts chips order ], "timeline" => %w[ record date beside texts ], "list" => %w[ record texts ] }.freeze
        KINDS = [ *OPENINGS.keys, "detail", "form", "pages" ].freeze
        # The pages of the Core that may offer a command of the package's, each by the reading of the one record it is of (Snapshot::READINGS).
        PAGES = %w[ person project ].freeze
        # Those spec/11 §7 has and nothing draws yet: a package that names one is refused by its name.
        LATER = %w[ matrix ].freeze
        TEMPLATE = "extension_pages/declarative/page"
        MAX_TEXTS = 3
        MAX_CHIPS = 4
        MAX_MARKS = 3

        # Whether the files a manifest lists make a page: one opening, and the detail of its records.
        def self.page?(names) = (names - KINDS).empty? && names.include?("detail") && names.intersection(OPENINGS.keys).one?

        # `opening` is the one the page has, and `type` the type of record it is of. `beside` stands beside a card's code, `texts` under its
        # title and `chips` at its foot; `order` is the date the records are in order of. `fields` are the detail's, `marks` its commands that
        # say yes to one field, and `create` and `edit` the commands of the two forms. `pages` are the commands offered on the Core's, by page.
        attr_reader :opening, :type, :beside, :texts, :chips, :order, :fields, :marks, :create, :edit, :pages

        def initialize(document, types:, commands:)
          @commands = commands
          @opening = OPENINGS.keys.find { document.key?(it) }
          first = mapping(document[opening], [ opening ], known: OPENINGS.fetch(opening))
          @type = types.find { it.name == first["record"] && (it.moves || !board?) } ||
            refuse_outside([ opening, "record" ], first["record"], types.select { it.moves || !board? }.map(&:name), board? ? :board_record : :outside)
          @beside = one(first, opening, "beside", shown)
          @texts = some(first, opening, "texts", shown - [ type.title ], max: MAX_TEXTS)
          @chips = some(first, opening, "chips", yes_or_no + type.fields.values.select { it.type == "choice" }.map(&:name), max: MAX_CHIPS, why: :chip)
          @order = one(first, opening, day = timeline? ? "date" : "order", days = type.fields.values.select { it.type == "date" }.map(&:name), why: :day)
          refuse_outside [ opening, day ], nil, days if timeline? && order.nil?

          detail = mapping(document["detail"], [ "detail" ], known: %w[ fields marks ])
          @fields = detail.key?("fields") ? some(detail, "detail", "fields", shown, max: shown.size) : shown
          @marks = some(detail, "detail", "marks", own.select { marks?(it) }.map(&:name), max: MAX_MARKS, why: :mark).map { named_command(it) }.freeze

          form = document.key?("form") ? mapping(document["form"], [ "form" ], known: %w[ create edit ]) : {}
          @create, @edit = [ [ "create", %w[ create generate ], :form_create ], [ "edit", %w[ revise ], :form_edit ] ].map do |key, acts, why|
            one(form, "form", key, own.select { acts.include?(it.act) }.map(&:name), why:)&.then { named_command(it) }
          end
          refuse_at [ "form" ], :form_empty if document.key?("form") && create.nil? && edit.nil?
          @pages = document.key?("pages") ? pages_of(document["pages"]) : {}.freeze
          freeze
        end

        def board? = opening == "board"
        def timeline? = opening == "timeline"

        # The commands with a control on these screens or on a page of the Core's. A move has one on the board and on the record's page while it is open.
        def commands = @commands.select { moves.include?(it) || it.equal?(create) || it.equal?(edit) || marks.include?(it) || pages.value?(it) }

        # The moves of the type, by the state each goes from: in the package's own order, so each has the same key everywhere.
        def moves = own.select(&:move)

        # The fields of a record by how much of what is written in them these screens draw, each list with those before it: whole, on the record's
        # page; cut when it is long; that, but for a no; and a day alone.
        def draws
          [ [ type.title, *fields ], [ beside ], [ *texts, *chips ], [ (order if timeline?) ] ].each_with_object([]) { |drawn, lists| lists << ([ *lists.last, *drawn ] & type.fields.keys) }
        end

        # `address` is the page's own; its commands stay under the package's name.
        def register(points, address: type.extension)
          extension, title = type.extension, type.worded(points.manifest.title)
          I18n.backend.store_translations(I18n.default_locale, extension_packages: { extension.to_sym => { title: } })
          points.page(key = "pacote_#{extension}", path: "/#{address}", title: "extension_packages.#{extension}.title", template: TEMPLATE, with: self)
          points.nav_item(key, label: "extension_packages.#{extension}.title", path: "/#{address}")
        end

        # `asked` is what the address asks for beside the record: the page of the records (`pagina`) or, on a board, a column (`coluna`).
        def call(code, asked = {})
          record = ::ExtensionRecord.of(type).find_by(code: ::Codes.parse(code) || code) if code
          page = whole(asked["pagina"])

          if !board?
            Rows.new(self, in_order, open: record, gone: code.present? && record.nil?, page:)
          elsif code
            Card.new(record, self) if record
          else
            Board.new(self).then { |board| (column = board.column_at(whole(asked["coluna"]))) ? Rows.new(self, column.records, column:, page:) : board }
          end
        end

        # The day a record is in order of, as the database reads it: none when it kept what is no day, as Typed has it.
        def day
          kept = Arel::Nodes::NamedFunction.new("json_extract", [ ::ExtensionRecord.arel_table[:document], Arel::Nodes.build_quoted("$.#{order}") ])
          Arel::Nodes::Case.new.when(Arel::Nodes::NamedFunction.new("date", [ kept ]).eq(kept)).then(kept)
        end

        private
          # The newest first: by the day the timeline goes by, those with none at the end, and then as they were registered.
          def in_order
            records = ::ExtensionRecord.of(type)
            (order ? records.order(day.desc.nulls_last) : records).order(id: :desc)
          end

          # A number the address gives, or nothing.
          def whole(text) = (text.to_i if text.is_a?(String) && text.match?(/\A\d{1,9}\z/))

          def own = @commands.select { it.type == type }
          def named_command(name) = own.find { it.name == name }
          def marks?(command) = command.act == "revise" && command.fields.one? && type.fields[command.fields.sole].type == "boolean"

          # Each page named offers a command that makes a reading of what that page is of, so one press has all the command asks.
          def pages_of(declared)
            declared = mapping(declared, [ "pages" ], known: PAGES)
            refuse_at [ "pages" ], :pages_empty, known: Declarative.listed(PAGES) if declared.empty?
            declared.keys.index_with { |page| named_command(one(declared, "pages", page, own.select { it.act == "generate" && type.snapshot.asking(page, nil) }.map(&:name), why: :page)) }.freeze
          end

          # What a screen may show of a record: its fields and what Brain works out, by name.
          def shown = type.fields.keys + type.computed.keys

          def yes_or_no
            type.fields.values.select { it.type == "boolean" }.map(&:name) + type.computed.values.select { it.type == "boolean" }.map(&:name)
          end

          # `why` says what a name that is none of the `known` had to be.
          def one(document, screen, key, known, why: :outside)
            document[key].tap { refuse_outside [ screen, key ], it, known, why if document.key?(key) && known.exclude?(it) }
          end

          def some(document, screen, key, known, max:, why: :outside)
            names = document.fetch(key, [])
            refuse_at([ screen, key ], :list, max:) unless names.is_a?(Array) && names.size <= max && names.uniq == names
            refuse_outside [ screen, key ], (names - known).first, known, why if (names - known).any?
            names.dup.freeze
          end

          def file = FILE
      end
    end
  end
end
