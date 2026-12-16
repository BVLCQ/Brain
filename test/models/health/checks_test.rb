require "test_helper"

# Saúde's checks (B-07, spec/08 §6), the port of Brain 2's `doctor`: one finding per check, with its level and its
# cause in plain words, never a path or a command (L-07).
class Health::ChecksTest < ActiveSupport::TestCase
  include TaskTestHelper

  test "finds every original's file in its folder" do
    finding = Health::Checks.originals

    assert_equal [ "originals", "ok" ], [ finding.check, finding.level ]
    assert_equal "Todos os originais estão na pasta.", finding.cause
    assert_includes Health::Checks.all, finding
  end

  # P-05: the folder is for looking, not for editing, so a file renamed or moved there by hand is a broken original.
  test "reports an original whose file is missing" do
    File.delete(ActiveStorage::Blob.service.path_for(originals(:manual_forno).file.key))

    finding = Health::Checks.originals

    assert_equal [ "originals", "erro" ], [ finding.check, finding.level ]
    assert_equal "O arquivo de 1 original sumiu da pasta (renomeado ou movido à mão): SRC-0905 (manual-do-forno.md). " \
      "Devolva-o ao lugar, com o mesmo nome.", finding.cause
  end

  test "reports every original whose file is missing, in code order" do
    [ :slack_forno, :planta_reforma ].each { File.delete(ActiveStorage::Blob.service.path_for(originals(it).file.key)) }

    finding = Health::Checks.originals

    assert_equal "Os arquivos de 2 originais sumiram da pasta (renomeados ou movidos à mão): SRC-0902 (planta-da-reforma.md) " \
      "e SRC-0904 (slack-forno-e-farinha.md). Devolva-os ao lugar, com os mesmos nomes.", finding.cause
    assert_no_match %r{/}, finding.cause
  end
end
