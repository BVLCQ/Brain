# Keys that sign releases and their papers of passage (P8-21), made for one test and kept nowhere.
module SigningKeys
  Passages = Brain::Updater::Passages

  private
    def new_key = OpenSSL::PKey.generate_key("ED25519")

    # The papers from the first of these keys to the last, one after the other.
    def papers_through(*keys)
      keys.each_cons(2).inject(Passages.new("")) { |papers, (old, new)| papers.add(old, new) }.text
    end

    # One paper alone, signed by whoever is told and over any statement: what Passages itself never writes.
    def paper(from, to, by: from, heading: Passages::HEADING, ids: [ from, to ].map { Passages.id(it) })
      statement = "#{heading}\nfrom #{ids.first}\nto #{ids.last}\n"
      "#{statement}signature #{[ by.sign(nil, statement) ].pack("m0")}\n"
    end

    # Each way a file of papers can be wrong whoever reads it, by name. `publish` checks them with code of its own, since it has no
    # checkout: it and an installed Brain refuse the same list. All of them would lead from `first` to `last`.
    def broken_papers(first, last)
      middle, other = new_key, new_key
      good = papers_through(first, middle, last)
      agreement = OpenSSL::PKey.generate_key("X25519")
      {
        "signed by another key" => paper(first, last, by: other),
        "signed by the key it goes to" => paper(first, last, by: last),
        "a key that is of another kind" => paper(first, middle) + paper(middle, agreement, ids: [ Passages.id(middle), [ agreement.public_to_der ].pack("m0") ]),
        "bytes that are no key" => paper(first, last, ids: [ Passages.id(first), [ "x" * 44 ].pack("m0") ]),
        "another heading" => paper(first, last, heading: "brain-release-signing-key-passage v2"),
        "a loop" => papers_through(first, middle) + paper(middle, first) + paper(first, last),
        "a paper to the key it leaves" => paper(first, first) + paper(first, last),
        "a paper that leads back to a key that was left" => papers_through(first, middle, last) + paper(last, middle) + paper(middle, last),
        "two papers from one key" => paper(first, other) + paper(first, last),
        "a paper missing in the middle" => papers_through(first, middle) + paper(other, last),
        "the papers out of order" => paper(middle, last) + paper(first, middle),
        "the same paper twice" => paper(first, last) * 2,
        "a paper cut short" => good.chomp,
        "something after the last paper" => "#{good}\n",
        "something before the first" => "\n#{good}",
        "a byte order mark" => "\uFEFF".b + good,
        "Windows' line ends" => good.gsub("\n", "\r\n"),
        "UTF-16" => good.encode("UTF-16LE").b,
        "a space more" => good.sub("from ", "from  "),
        "another line separator" => good.b.sub("\n".b, "\u2028".b),
        "a checksum among the papers" => "#{"0" * 64}  brain-3.0.0-linux-arm64.tar.gz\n#{good}",
        "too many papers" => papers_through(first, *Array.new(Passages::MAX - 1) { new_key }, other) + paper(other, last)
      }
    end
end
