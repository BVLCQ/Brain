require "test_helper"
require "support/qr_reader"

# The QR that lets a phone in, read back by the standard with a reader that shares nothing with it (QrReader).
class Phone::QrTest < ActiveSupport::TestCase
  test "says the text back at every version, at the least and the most each holds" do
    [ 1, 14, 15, 26, 27, 42, 43, 62, 63, 84, 85, 106, 107, 122, 123, 152, 153, 180, 181, 213, 214, 251, 252, 287 ].each do |length|
      text = "https://padaria-demo.rede.example/celular#".ljust(300, "K7PM2QXD")[0, length]
      qr = Phone::Qr.new(text)

      assert_equal text, QrReader.read(qr.rows), "#{length} bytes"
      assert_equal qr.rows, QrReader.rows_of(qr.path, qr.side), "#{length} bytes, drawn"
    end
  end

  test "draws the three corners, dark on light, with the light edge a camera needs" do
    qr = Phone::Qr.new("https://padaria-demo.rede.example/celular#K7PM2QXD")
    corner = [ "1111111", "1000001", "1011101", "1011101", "1011101", "1000001", "1111111" ]
    far = qr.size - 7
    [ [ 0, 0 ], [ 0, far ], [ far, 0 ] ].each { |y, x| assert_equal corner, qr.rows[y, 7].map { |row| row[x, 7].map { it ? 1 : 0 }.join } }
    assert_equal qr.size + 8, qr.side
    assert_match(/\AM4 4h7v1h-7z/, qr.path)
  end

  test "holds the longest address there may be, and refuses more than it can say" do
    longest = "https://#{([ "a" * 63 ] * 4).join(".")[0, 253]}:65535/celular#K7PM2QXD"

    assert_equal longest, QrReader.read(Phone::Qr.new(longest).rows)
    assert_raises(ArgumentError) { Phone::Qr.new("a" * 288) }
  end

  test "says nothing of its text when it is printed" do
    qr = Phone::Qr.new("K7PM2QXD")
    assert_equal "#<Phone::Qr version=1>", qr.inspect, "neither its letters nor their bytes"
  end
end
