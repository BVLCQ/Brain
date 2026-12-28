module Brain2Import
  # The goals as Brain 2 itself counts them (C-07 as amended by Q-111, spec/09 §3): its own program, on a temporary copy of what the
  # numbers come from. The Core makes the copy's folder, runs the program and lets the copy go; this says what goes in it, what is
  # run and what the answer means. Neither the documents nor the file of his keys is copied.
  class OwnGoals
    PARTS = Folder::PARTS.slice(:ledger, :plan, :brain).freeze
    SCRIPT = File.expand_path("../../../lib/brain2_import/goals.py", __dir__)

    def initialize(folder, copy:)
      @folder, @copy = folder, Pathname(copy)
    end

    # `{ code, progress, health }` of each goal, or why there are none: `:no_program` or `:unreadable`. The block runs the script in
    # the copy and answers what it printed. One that finds the folder in another state than `fingerprint` answers `:changed`.
    def read(fingerprint)
      program = @folder.program
      return :no_program if program.empty?

      program.each { |file| copy file, "program/#{file.relative_path_from(@folder.root)}" }
      PARTS.each { |part, path| @folder.part(part)&.then { copy it, "instance/#{path}" } }
      return :changed unless Folder.new(@folder.root).fingerprint == fingerprint

      goals_in(yield(SCRIPT)) || :unreadable
    end

    private
      # A file of the owner's alone, whatever it was there.
      def copy(file, to)
        to = @copy.join(to)
        to.dirname.mkpath(mode: 0o700)
        File.open(to, File::WRONLY | File::CREAT | File::EXCL, 0o600) { IO.copy_stream(file.to_s, it) }
      end

      def goals_in(answer)
        goals = JSON.parse(answer)
        goals if goals.is_a?(Array) && goals.all? { goal?(it) } && goals.uniq { it["code"] }.size == goals.size
      rescue JSON::ParserError
        nil
      end

      def goal?(goal)
        goal.is_a?(Hash) && goal.keys.sort == %w[ code health progress ] && goal["code"].is_a?(String) && goal["code"].match?(/\AGOAL-\d{1,9}\z/) &&
          goal["health"].is_a?(String) && (goal["progress"].nil? || (goal["progress"].is_a?(Integer) && goal["progress"].between?(0, 100)))
      end
  end
end
