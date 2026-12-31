# frozen_string_literal: true

require "openssl"

module Brain
  module Updater
    # The papers of passage (spec/08 §5, ADR-0008): each says which key that signs releases was left and which one takes its
    # place, and is signed once, by the private half of the one that was left. A release carries all of them, oldest first, so
    # a Brain that holds any of those keys walks from it to the last one, whatever releases it missed. They only say which key
    # to ask for: the release's own signature by that key is still needed.
    #
    # There is one way to write a paper, and the file is papers and nothing else, so no text has two readings:
    #
    #   brain-release-signing-key-passage v1
    #   from <the key that was left: its DER, in base64>
    #   to <the key that takes its place>
    #   signature <Ed25519 over the three lines above, in base64>
    #
    # The first line keeps it apart from the other thing the same key signs, a release's SHA256SUMS, which `script/release sign`
    # takes only when each of its lines is a checksum's.
    #
    # Read by the running Brain, `script/release` and `script/release-key`, so: no gem, and nothing the Mac's own old Ruby cannot parse.
    class Passages
      class Invalid < StandardError; end

      KEY_FILE = "config/release_signing_key.pem"
      NAME = "release_signing_passages.txt"
      FILE = "config/#{NAME}"

      # The first version of the line of keys in use. It moves only when a key was lost or stolen: no paper leads out of that one, so
      # whoever has a version before this one installs again (spec/08 §5), and the first version of the new key is written here.
      # `script/release` and `script/release-key` go by it.
      KEYS_SINCE = "3.0.0"

      HEADING = "brain-release-signing-key-passage v1"
      KEY = %r{[A-Za-z0-9+/]{59}=}
      PAPER = %r{\G(?<statement>#{HEADING}\nfrom (?<from>#{KEY})\nto (?<to>#{KEY})\n)signature (?<signature>[A-Za-z0-9+/]{86}==)\n}n
      MAX = 32
      MAX_BYTES = MAX * (HEADING.bytesize + 230)

      class << self
        # The papers a file holds; none when there is no file, as before the first change of key.
        def read(path)
          File.exist?(path) ? File.binread(path) : ""
        end

        # A key as the papers write it, from its PEM or an OpenSSL key, either half.
        def id(key)
          # The empty password is so that OpenSSL never asks a terminal for one.
          key = OpenSSL::PKey.read(key, "") unless key.is_a?(OpenSSL::PKey::PKey)
          raise Invalid, "a key is not Ed25519" unless key.oid == "ED25519"

          [ key.public_to_der ].pack("m0")
        rescue OpenSSL::PKey::PKeyError
          raise Invalid, "a key cannot be read"
        end
      end

      # The papers as the file has them, and the keys they name, from the first one left to the one in force.
      attr_reader :text, :keys

      # Refuses the whole file for one thing out of place, whoever holds which key.
      def initialize(text)
        @text = text.b.freeze
        raise Invalid, "the papers of passage are too big" if @text.bytesize > MAX_BYTES

        @keys = []
        position = 0
        while position < @text.bytesize
          paper = PAPER.match(@text, position)
          raise Invalid, "a paper of passage is not written as one" unless paper

          take(paper)
          position = paper.end(0)
        end
        @keys.freeze
      end

      def none?
        keys.empty?
      end

      def full?
        keys.size > MAX
      end

      # The key, as a PEM, that a release with these papers must be signed by, for a Brain that holds `held`. `own` is the papers
      # that Brain has: the release's must begin with them, whole. So a key it left, which its own papers name, is never taken again.
      def follow(held, own: "")
        held = self.class.id(held)
        own = Passages.new(own)
        raise Invalid, "this Brain's own papers do not end at the key it holds" unless own.none? || own.keys.last == held
        raise Invalid, "the release's papers do not go on from this Brain's own" unless text.start_with?(own.text)
        raise Invalid, "no paper leaves the key this Brain holds" unless none? || keys.include?(held)

        public_key(none? ? held : keys.last).public_to_pem
      end

      # These papers and one more, from `old`, the private key in force, to `new`.
      def add(old, new)
        statement = "#{HEADING}\nfrom #{self.class.id(old)}\nto #{self.class.id(new)}\n"
        Passages.new("#{text}#{statement}signature #{[ old.sign(nil, statement) ].pack("m0")}\n")
      end

      private
        def take(paper)
          from, to = paper[:from], paper[:to]
          raise Invalid, "a paper does not leave the key that the one before it goes to" unless none? || keys.last == from

          keys << from if none?
          raise Invalid, "a paper goes back to a key that was left" if keys.include?(to)
          raise Invalid, "a paper is not signed by the key it leaves" unless signed?(paper)

          public_key(to)
          keys << to
        end

        def signed?(paper)
          # `m0` takes one text for each run of bytes, so a signature has no second way to be written.
          public_key(paper[:from]).verify(nil, paper[:signature].unpack1("m0"), paper[:statement])
        rescue ArgumentError, OpenSSL::PKey::PKeyError
          false
        end

        # Of the texts that decode to a key, only the one Brain writes: another would be a second name for the same key.
        def public_key(id)
          key = OpenSSL::PKey.read(id.unpack1("m0"), "")
          raise Invalid, "a paper names what is not an Ed25519 key" unless self.class.id(key) == id

          key
        rescue ArgumentError, OpenSSL::PKey::PKeyError
          raise Invalid, "a paper names what is not a key"
        end
    end
  end
end
