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

  # One page with this content: `filters` it goes through, their `parms`, and a crop box `crop` points wide.
  def page(content, filters: nil, parms: nil, crop: nil)
    assemble([ "<< /Type /Catalog /Pages 2 0 R >>", "<< /Type /Pages /Kids [ 3 0 R ] /Count 1 >>",
      "<< /Type /Page /Parent 2 0 R /MediaBox [ 0 0 612 792 ]#{" /CropBox [ 0 0 #{crop} 792 ]" if crop} /Resources << /Font << /F1 5 0 R >> >> /Contents 4 0 R >>",
      "<< /Length #{content.bytesize}#{" /Filter [ #{filters} ]" if filters}#{" /DecodeParms << #{parms} >>" if parms} >>\nstream\n".b + content.b + "\nendstream".b,
      "<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica /Encoding /WinAnsiEncoding >>" ])
  end

  # The files of #68, each small on disk. Two letters `columns` apart, which the reader joins with as many spaces: more of them than
  # the issue's 300 million, which a fast machine is done with between two looks at its memory.
  def far_apart(columns = 1_000_000_000)
    page("BT /F1 12 Tf 1 0 0 1 0 700 Tm (a) Tj 1 0 0 1 #{columns * 6} 700 Tm (b) Tj ET", crop: columns * 7)
  end

  # One number of `digits` digits, which holds the interpreter while it is converted.
  def long_number(digits = 40_000_000)
    page(Zlib::Deflate.deflate("9" * digits + " 0 Td", Zlib::BEST_SPEED), filters: "/FlateDecode")
  end

  # `count` pairs of the graphics state's save and restore, which the reader must count one by one and none of which it
  # answers as text: the processor's time, not memory, and no token of them is long.
  def ops(count = 20_000_000)
    page(Zlib::Deflate.deflate("q Q\n" * (count / 2), Zlib::BEST_SPEED), filters: "/FlateDecode")
  end

  # Rows of the PNG predictor, for which the reader makes an array of numbers each.
  def predicted(bytes = 120 * 1_048_576)
    page(Zlib::Deflate.deflate("\0".b * bytes, Zlib::BEST_SPEED), filters: "/FlateDecode", parms: "/Predictor 12 /Columns 5")
  end

  # A page that draws a form, which draws the next one `times` times, and so on for `levels`: a few kilobytes that ask for
  # `times` to the power of `levels` drawings, all of them blank. No deeper than a reader takes, so what ends it is how many.
  def nested(levels: 20, times: 3)
    assemble([ "<< /Type /Catalog /Pages 2 0 R >>", "<< /Type /Pages /Kids [ 3 0 R ] /Count 1 >>",
      "<< /Type /Page /Parent 2 0 R /MediaBox [ 0 0 612 792 ] /Resources << /XObject << /Next 5 0 R >> >> /Contents 4 0 R >>",
      "<< /Length 8 >>\nstream\n/Next Do\nendstream",
      *levels.times.map do |level|
        content, resources = level == levels - 1 ? [ "q Q", "" ] : [ ([ "/Next Do" ] * times).join(" "), " /XObject << /Next #{level + 6} 0 R >>" ]
        "<< /Type /XObject /Subtype /Form /BBox [ 0 0 612 792 ] /Resources <<#{resources} >> /Length #{content.bytesize} >>\nstream\n#{content}\nendstream"
      end ])
  end

  # Zeros deflated twice.
  def bomb(bytes = 180 * 1_048_576)
    page(Zlib::Deflate.deflate(Zlib::Deflate.deflate("\0".b * bytes, Zlib::BEST_SPEED)), filters: "/FlateDecode /FlateDecode")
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
