module Brain
  module Extensions
    module Declarative
      class Screens
        # One record as the screens show it: each value beside the package's word for it, and the controls its commands would
        # take now, and no other.
        class Card
          include Typed

          # A value of the record: a text of somebody's, or a number, a date or a yes of its own type. `code` is the record a link
          # names, `person` the slug of the one a field is, when that is somebody Brain has, `gone` whether it went away since; `failed` that Brain could not work it out.
          Shown = Data.define(:name, :label, :value, :code, :person, :gone, :failed)
          # Words of somebody's, and the package's label of an option. Any other text of a value is Brain's writing of a number.
          Words, Label = Class.new(String), Class.new(String)
          # A press on the page. `to` is the place of the column it leads to.
          Press = Data.define(:command, :label, :key, :to, :params)
          # The letters a package's presses take, in its own order: none is one of the shell's or of these pages' own.
          KEYS = %w[ m p o r s t w x z y h ].freeze

          attr_reader :record, :screens

          delegate :code, :type, :open_moves, to: :record

          # `there` are the codes its links name that a record still has: a board asks them once, for all of its cards.
          def initialize(record, screens, there: ::ExtensionRecord.standing([ record ]))
            @record, @screens, @there = record, screens, there
          end

          def title = record.title.to_s
          # The rest of these is of a type with states.
          def states? = !type.moves.nil?
          def state = type.state_label(record.current_state)
          def dropped? = states? && type.moves.states.exclude?(record.current_state)
          def place = type.moves.states.index(record.current_state)
          def states = type.moves.states.map { type.state_label(it) }

          # A newer version of the package wrote it: it is read, and nothing here changes it.
          def read_only? = record.newer?

          # The day it is in order of; none when it kept what is no day.
          def day = (field_value(type.fields[screens.order], record.document[screens.order], type) if screens.order)

          def beside = screens.beside&.then { show(it) }
          def texts = screens.texts.map { show(it) }.select { it.value.present? }
          def fields = screens.fields.map { show(it) }

          # A yes says its label, a no says nothing, and a choice says the option.
          def chips
            screens.chips.map { show(it) }.filter_map { it.value == true ? it.label : (it.value if it.value.class.in?([ Words, Label ])) }
          end

          def moves
            open = open_moves
            screens.moves.each_with_index.filter_map do |command, index|
              press(command, type.texts.dig("moves", command.move.name), index, to: type.moves.states.index(command.move.to)) if open.include?(command.key)
            end
          end

          # A yes that is still to say, when the record would take it.
          def marks
            return [] if read_only?

            screens.marks.each_with_index.filter_map do |command, index|
              field = command.fields.sole
              press(command, type.texts.dig("fields", field), screens.moves.size + index, field => true) if record.fields[field] != true && record.change_problem(field, true, taken: command.fields).nil?
            end
          end

          def edit = (screens.edit unless read_only?)

          # What Brain read for it, whatever its package says today; nil when it is no reading.
          def reading = (::Extension::Snapshot::Kept.new(record) if record.snapshot)

          # The same reading, taken again, of what there still is.
          def again
            asked = record.asked_again(@there) if screens.create&.act == "generate" && !read_only?
            Press.new(command: screens.create, label: nil, key: KEYS[screens.moves.size + screens.marks.size], to: nil, params: asked) if asked
          end

          private
            def press(command, label, index, to: nil, **params)
              Press.new(command:, label:, key: KEYS[index], to:, params: { code:, **params })
            end

            def show(name)
              if (field = type.fields[name])
                kept = record.document[name]
                shown(name, type.texts.dig("fields", name), read(field), code: (kept if field.type == "link"), person: (kept if field.type == "person" && @there[kept]))
              else
                shown(name, type.texts.dig("computed", name), written(computed_value(type.computed[name].type, computed.first[name])), failed: computed.last.key?(name))
              end
            end

            def shown(name, label, value, code: nil, person: nil, failed: false)
              Shown.new(name:, label:, value:, code:, person:, failed:, gone: code.present? && @there.exclude?(code))
            end

            # What the record kept and today's field would refuse is shown as it was written.
            def read(field)
              kept = record.document[field.name]
              return Words.new((@there[kept] || kept).to_s) if field.type == "person" && !kept.nil?

              value = written(field_value(field, kept, type))
              value.nil? && !kept.nil? ? Words.new(kept.to_s) : value
            end

            def written(value)
              case value
              when nil, true, false, Date then value
              when Numeric then told(value)
              when Name then Label.new(value.label)
              else Words.new(told(value))
              end
            end

            def computed = @computed ||= type.compute(record.document, record.current_state)
        end
      end
    end
  end
end
