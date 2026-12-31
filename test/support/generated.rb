# Input nobody thought of (P10-01b): a test says how to make one from a Random and what must hold of every one, and `for_generated` tries
# many. The one that falls is made smaller while it still falls the same way, and is shown with what makes it again:
#
#   for_generated(300, ->(random) { strange_text(random, %w[ hoje +3d ]) }) { |text| assert_reads_or_refuses text }
#   # GENERATED_SEED=412000017 GENERATED_RUNS=1 bin/rails test … -n "/…/"
#
# The suite's seed is fixed, so its inputs are the same list each time and nobody's change turns red for a fault that was there before it. New
# ones are a campaign's, by hand: GENERATED_RUNS=200000 alone draws a seed and prints it. What ever fell stays in its test as an example.
module Generated
  # What readers trip on: controls and escapes, line breaks and spaces of every kind, what is not drawn or turns the text around, accents
  # alone, digits and letters of other scripts or that fold to others, and bytes that are no UTF-8 (a lone surrogate and half a letter among them).
  STRANGE = [ "\0", "\a", "\b", "\e", "\e[31m", "\e]0;", "\e\\", "\u009B", "\x7F", "\t", "\n", "\r", "\v", "\f", " ", "\u0085", "\u00A0", "\u2028", "\u2029", "\u3000",
    "\u200B", "\u200D", "\uFE0F", "\u202E", "\u2066", "\u2069", "\uFEFF", "\u{E0041}", "\uFFFD", "\uFFFE", "\u0301", "\u0316", "\u0327", "é", "ç", "ß", "İ", "ſ", "\u212A", "Ａ", "３", "٣",
    "²", "½", "👩‍🍳", "\u{1F35E}", "\xFF", "\xC3", "\xED\xA0\x80", "\xF4\x90\x80\x80", "\"", "'", "`", "<", ">", "&", "\\", "/", "-", "+", ":", ".", "#", "*", "%", "{", "}", "[", "]", "|", "0", "9", "a" ].freeze

  # How long one input may keep the processor, and how many smaller ones are tried when it falls.
  PATIENCE = 1.0
  TRIES = 400
  # The clock on the wall only ends what never does: the processor's own time judges the rest, since a busy machine makes anything wait.
  AT_LEAST = 30

  SEED = 412_000_000

  def for_generated(count, from, within: PATIENCE, &holds)
    first = first_seed

    ENV.fetch("GENERATED_RUNS", count).to_i.times do |turn|
      input = from.call(Random.new(first + turn))
      fault = fault_in(input, within, &holds) or next
      input, fault = smallest(input, fault) { fault_in(it, within, &holds) }
      flunk "GENERATED_SEED=#{first + turn} GENERATED_RUNS=1 makes it again. The smallest that falls:\n#{input.inspect}\n#{fault.class}: #{fault.message}\n#{ours(fault).first(5).join("\n")}"
    end
  end

  # Some of the pieces, in any order and number, with strange characters among them; now and then one of them over and over.
  def strange_text(random, pieces, most: 12)
    Array.new(random.rand(0..most)) do
      piece = random.rand(3).zero? ? STRANGE.sample(random:) : pieces.sample(random:)
      random.rand(40).zero? ? piece * random.rand(2..2_000) : piece
    end.join
  end

  private
    def first_seed
      if ENV["GENERATED_SEED"]
        ENV["GENERATED_SEED"].to_i
      elsif ENV["GENERATED_RUNS"]
        (Random.new_seed % 1_000_000 * 1_000_000).tap { puts "#{self.class}##{name}: GENERATED_SEED=#{it} GENERATED_RUNS=#{ENV["GENERATED_RUNS"]}" }
      else
        SEED
      end
    end

    def fault_in(input, within)
      started = Process.clock_gettime(Process::CLOCK_THREAD_CPUTIME_ID)
      Timeout.timeout([ within * 30, AT_LEAST ].max) { yield input }
      taken = Process.clock_gettime(Process::CLOCK_THREAD_CPUTIME_ID) - started
      Timeout::Error.new("kept the processor for #{taken.round(2)} s") if taken > within
    rescue Minitest::Assertion, StandardError, SystemStackError => fault
      fault
    end

    # The smaller ones must fall in the same place: one that is no input at all falls too, somewhere else.
    def smallest(input, fault)
      tries, place = TRIES, [ fault.class, ours(fault).first ]
      loop do
        smaller = smaller_than(input).find do |candidate|
          return [ input, fault ] if (tries -= 1).negative?
          found = yield(candidate)
          fault = found if found && [ found.class, ours(found).first ] == place
        end
        smaller.nil? ? (return [ input, fault ]) : input = smaller
      end
    end

    def ours(fault) = fault.backtrace.to_a.grep(/\A#{Regexp.escape(Rails.root.to_s)}\/(?!test\/support)/)

    # The same with a part taken out, half of it first and one character or item last; and then with one of its items, or values, smaller.
    def smaller_than(input)
      case input
      when Hash then input.keys.lazy.map { input.except(it) } + input.lazy.flat_map { |key, value| smaller_than(value).map { input.merge(key => it) } }
      when Array then parts_out_of(input) + input.each_index.lazy.flat_map { |at| smaller_than(input[at]).map { [ *input[0...at], it, *input[at + 1..] ] } }
      when String then parts_out_of(input)
      else [].lazy
      end
    end

    def parts_out_of(input)
      sizes = input.empty? ? [] : Enumerator.produce(input.size.ceildiv(2)) { it == 1 ? raise(StopIteration) : it.ceildiv(2) }
      sizes.lazy.flat_map { |size| (0...input.size).step(size).lazy.map { |at| input[0...at] + input[[ at + size, input.size ].min..] } }
    end
end
