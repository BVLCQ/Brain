# The bakery's PDFs ("Forno & Farinha", AGENTS.md), written here from their text rather than kept as binary fixtures: the
# data gate cannot read inside a PDF (A-07), and these say plainly what they hold. Each is a whole PDF 1.4 (Helvetica in
# WinAnsiEncoding, one content stream per page, a cross-reference table with its byte offsets), as small as one can be, so
# any reader opens it as it would a real one.
module BakeryPdf
  # Two pages of the renovation's budget, with accents.
  BUDGET = [
    [ "Forno & Farinha - Orçamento da reforma", "caio-demo pede a aprovação do orçamento até sexta.", "Decisão: o forno novo fica na parede do fundo." ],
    [ "Página 2", "heitor-demo confere a massa madre antes da obra." ]
  ].freeze

  # A page and nothing written on it: the shape of a scan, whose words are only in its pictures.
  SCAN = [ [] ].freeze

  module_function

  def bytes(pages)
    objects = [ "<< /Type /Catalog /Pages 2 0 R >>",
      "<< /Type /Pages /Kids [ #{pages.each_index.map { "#{4 + it * 2} 0 R" }.join(" ")} ] /Count #{pages.size} >>",
      "<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica /Encoding /WinAnsiEncoding >>" ]
    pages.each_with_index do |lines, index|
      content = lines.empty? ? "" : "BT /F1 12 Tf 72 760 Td 16 TL\n#{lines.map { "(#{literal(it)}) '\n" }.join}ET\n"
      objects << "<< /Type /Page /Parent 2 0 R /MediaBox [ 0 0 612 792 ] /Resources << /Font << /F1 3 0 R >> >> /Contents #{5 + index * 2} 0 R >>"
      objects << "<< /Length #{content.bytesize} >>\nstream\n#{content}endstream"
    end

    assemble(objects)
  end

  # A bomb: one page whose content stream is `bytes` of zeros deflated twice and written in hex, behind the stacked
  # filters `/ASCIIHexDecode /FlateDecode /FlateDecode`. A few kilobytes on disk, `bytes` once decoded. The zeros are
  # deflated a megabyte at a time, so building it never holds them whole, and first at the fastest level: the second pass
  # packs what that leaves.
  def bomb(bytes)
    deflater, megabyte, once = Zlib::Deflate.new(Zlib::BEST_SPEED), "\0".b * 1_048_576, "".b
    (bytes / megabyte.bytesize).times { once << deflater.deflate(megabyte) }
    once << deflater.finish

    filtered "#{Zlib::Deflate.deflate(once, Zlib::BEST_COMPRESSION).unpack1("H*")}>", %w[ ASCIIHexDecode FlateDecode FlateDecode ]
  end

  # One page whose content stream is `stream` as it is, behind the filters named.
  def filtered(stream, filters)
    assemble([ "<< /Type /Catalog /Pages 2 0 R >>", "<< /Type /Pages /Kids [ 3 0 R ] /Count 1 >>",
      "<< /Type /Page /Parent 2 0 R /MediaBox [ 0 0 612 792 ] /Contents 4 0 R >>",
      "<< /Length #{stream.bytesize} /Filter [ #{filters.map { "/#{it}" }.join(" ")} ] >>\nstream\n#{stream}\nendstream" ])
  end

  def assemble(objects)
    pdf = "%PDF-1.4\n%\xE2\xE3\xCF\xD3\n".b
    offsets = objects.each_with_index.map do |body, index|
      pdf.bytesize.tap { pdf << "#{index + 1} 0 obj\n#{body}\nendobj\n".b }
    end
    xref = pdf.bytesize
    pdf << "xref\n0 #{objects.size + 1}\n0000000000 65535 f \n"
    offsets.each { pdf << format("%010d 00000 n \n", it) }
    pdf << "trailer\n<< /Size #{objects.size + 1} /Root 1 0 R >>\nstartxref\n#{xref}\n%%EOF\n"
  end

  # A PDF string literal in WinAnsi: its parentheses and backslashes escaped, and each byte past ASCII as an octal escape.
  def literal(line)
    line.encode("Windows-1252").b.gsub(/[()\\]/) { "\\#{it}" }.gsub(/[\x80-\xff]/n) { format("\\%03o", it.ord) }
  end
end
