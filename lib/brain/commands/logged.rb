module Brain
  module Commands
    # What the log keeps of a request's params and of a job's arguments (spec/01 §8): the codes, the dates, the numbers
    # and the closed choices, which is what a log is read for, and none of his words. It is a rule and not a list, so a
    # param of tomorrow is out of the log until its declaration says that it is one of those:
    #
    # - a word some command declares in an `enum:` stays, under the name it is declared for;
    # - what is shaped as a code, a date, an hour or a number stays, under a name no command takes a text by (a param is a
    #   text unless its type is another or it says `code: true`), so a phone typed in a note is his and a page's
    #   `TASK-0146` is not. A number of more than six digits stays only under a name declared as a number;
    # - anything else is filtered.
    #
    # The names are the declarations' of every command together, for the line "Started" is written before the router says
    # which command it is. A Declaration teaches its params as it is built, an extension's among them, and one that is
    # unloaded in development is taught again.
    module Logged
      MASK = ActiveSupport::ParameterFilter::FILTERED

      # A record's code or a commit's or a file's digest (never digits alone), a day or a month, an hour, a yes or a no.
      SHAPE = /\A(?:[A-Z]{2,10}-\d{1,9}(?:\.\d{1,9})*|(?=\d*[a-f])(?=[a-f]*\d)\h{7,64}|\d{4}-\d\d(?:-\d\d)?|\d\d:\d\d|true|false)\z/

      # A number: up to six digits anywhere, as a phone has eight or more, and up to nine under a name declared as a number.
      SHORT, NUMBER = /\A-?\d{1,6}(?:\.\d{1,9})?\z/, /\A-?\d{1,9}(?:\.\d{1,9})?\z/

      # A param's name, as Rails and an address write one: what whoever calls put there instead is a text too.
      NAME = /\A(?:[\w.-]|\[|\]|%5[BD])+\z/i

      @words, @texts, @numbers, @names = Hash.new { |words, name| words[name] = Set.new }, Set.new, Set.new, Set.new

      # Filters a request's params by the rule, and then by `filter_parameters`. Rails' own filter changes a text in place, which a
      # number sent as JSON is not, so the rule goes over the params by itself.
      class Filter
        def initialize(listed) = @listed = listed

        def filter(params) = @listed.filter(judged(params))

        private
          def judged(params)
            params.to_h { |name, value| [ Logged.name?(name, value) ? name : MASK, value_of(name, value) ] }
          end

          def value_of(name, value)
            case value
            when Hash then judged(value)
            when Array then value.map { value_of(name, it) }
            when ActionDispatch::Http::UploadedFile then value.dup.tap { it.original_filename = it.headers = MASK }
            when String, Numeric then Logged.keeps?(name, value.to_s) ? value : MASK
            else value
            end
          end
      end

      class << self
        def learn(declaration)
          learn_params declaration.params
        end

        def keeps?(name, value)
          # `task[link]`, `who[]`, and either as an address writes it.
          names = CGI.unescape(name.to_s).scrub("").downcase.scan(/\w+/)

          @words.key?(names.last) && @words[names.last].include?(value) ||
            !@texts.intersect?(names) && (shaped?(value) || @numbers.include?(names.last) && NUMBER.match?(value.b))
        end

        # Whether a param's name is one, and not a text put in its place: an address with no `=` has a name and nothing under it.
        def name?(name, value) = NAME.match?(name.to_s.b) && (!value.nil? || @names.include?(name.to_s))

        # `b`, as a text that came broken cannot be matched otherwise.
        def shaped?(value) = SHAPE.match?(value.b) || SHORT.match?(value.b)

        # An error as the log may have it: its class, and the place in Brain that raised it instead of its message, which quotes what
        # it was about.
        def unsaid(error) = error.exception("#{MASK} #{place(error)}".strip)

        def place(error)
          line = Rails.backtrace_cleaner.clean(Array(error.backtrace)).first || error.backtrace&.first
          line.to_s.delete_prefix("#{Rails.root}/")
        end

        private
          def learn_params(params)
            params.each do |name, spec|
              @names << name.to_s
              if spec[:enum] then @words[name].merge(spec[:enum].map(&:to_s))
              elsif spec[:fields] then learn_params(spec[:fields])
              elsif spec[:type].in?(%i[ string strings secret object ]) && !spec[:code] then @texts << name
              elsif spec[:type].in?(%i[ integer number ]) then @numbers << name
              end
            end
          end
      end
    end
  end
end
