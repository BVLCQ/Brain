# The open tasks compared with one another (G-08), which every page asks for: Revisão's badge counts what it finds. What it finds
# follows from the titles of all tasks and from what is compared of the open ones, and from nothing else, so the last answer is
# kept beside those very values and given again only while they are the same ones (P10-04). It reads them each time, which is
# two queries, and compares; it is never told that something changed.
class DuplicatePair::Scan
  class << self
    # Each pair as `[ id, other's id, score, why ]`, best first, judged or not.
    def found(threshold:)
      given = [ Task::Similarity.of_all, Task.compared(Task.active), threshold, I18n.locale ]
      last = @last
      return last.last if last && last.first == given

      scan(*given.first(3)).tap { @last = [ given, it ].freeze }
    end

    private
      def scan(index, compared, threshold)
        ids = compared.to_h { [ it.code, it.id ] }
        index.pairs(compared.map(&:profile), threshold:).filter_map { |profile, other|
          score, why = index.score(profile, other)
          [ [ -score, profile.code, other.code ], [ ids.fetch(profile.code), ids.fetch(other.code), score, why ].freeze ] if score >= threshold
        }.sort_by(&:first).map(&:last).freeze
      end
  end
end
