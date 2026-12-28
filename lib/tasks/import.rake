namespace :import do
  # The program that makes an imported Brain beside the one that runs (Backup::Restore::FromImport): Brain starts it, in a folder a
  # restore is making, with the order on its standard input. With no description, `rails -T` does not offer it.
  task beside: :environment do
    puts "", Backup::Restore::FromImport.answer(JSON.parse($stdin.read))
  end
end
