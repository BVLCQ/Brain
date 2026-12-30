module Brain
  module Commands
    # What the log keeps of a request's params and of a job's arguments (spec/01 §8): the codes, the dates, the numbers
    # and the closed choices, which is what a log is read for, and none of his words. It is a rule and not a list, so a
    # param of tomorrow is out of the log until its declaration says that it is one of those:
    #
    # - a word some command declares in an `enum:` stays, under the name it is declared for;
    # - what is shaped as a code, a date, an hour or a number stays, under a name no command takes a text by (a param is a
    #   text unless its type is another or it says `code: true`), so a phone typed in a note is his and a page's
    #   `TASK-0146` is not;
    # - anything else is filtered.
    #
    # The names are the declarations' of every command together, for the line "Started" is written before the router says
    # which command it is. A Declaration teaches its params as it is built, an extension's among them, and one that is
    # unloaded in development is taught again.
    module Logged
      MASK = ActiveSupport::ParameterFilter::FILTERED

      # A record's code or a commit's or a file's digest (never digits alone), a day or a month, an hour, and a number no
      # longer than an id: a phone and a CPF have ten digits or more.
      SHAPE = /\A(?:[A-Z]{2,10}-\d{1,9}(?:\.\d{1,9})*|(?=\d*[a-f])(?=[a-f]*\d)\h{7,64}|\d{4}-\d\d(?:-\d\d)?|\d\d:\d\d|-?\d{1,9}(?:\.\d{1,9})?|true|false)\z/

      @words, @texts = Hash.new { |words, name| words[name] = Set.new }, Set.new

      class << self
        # What Rails filters a request's params with, beside `filter_parameters` (config/initializers/filter_parameter_logging.rb).
        # Rails hands it a copy of each value, to be changed in place.
        def filter
          ->(name, value) do
            case value
            when String then value.replace(MASK) unless keeps?(name, value)
            when ActionDispatch::Http::UploadedFile then value.original_filename = value.headers = MASK
            end
          end
        end

        def learn(declaration)
          learn_params declaration.params
        end

        def keeps?(name, value)
          # `task[link]`, `who[]`, and either as an address writes it.
          names = CGI.unescape(name.to_s).scrub("").downcase.scan(/\w+/)

          @words.key?(names.last) && @words[names.last].include?(value) ||
            !@texts.intersect?(names) && shaped?(value)
        end

        def shaped?(value) = SHAPE.match?(value)

        private
          def learn_params(params)
            params.each do |name, spec|
              if spec[:enum] then @words[name].merge(spec[:enum].map(&:to_s))
              elsif spec[:fields] then learn_params(spec[:fields])
              elsif spec[:type].in?(%i[ string strings secret object ]) && !spec[:code] then @texts << name
              end
            end
          end
      end
    end
  end
end
