namespace :originals do
  desc "Move the originals stored under random keys into the folder by year and month (P-05; once, safe to run again)"
  task move_to_folders: :environment do
    report = Original.move_to_folders

    puts format("moved: %d · already in place: %d", report[:moved], report[:kept])
    puts "file missing: #{report[:missing].join(", ")}" if report[:missing].any?
    puts "copy did not match, kept where it was: #{report[:failed].join(", ")}" if report[:failed].any?
  end

  desc "List the originals whose file is not where Brain stored it (P-05: renamed or moved by hand); exits 1 if any"
  task check: :environment do
    missing = Original.missing_files

    if missing.empty?
      puts "every original's file is in place"
    else
      puts "file missing: #{missing.size}"
      missing.each { puts "#{it.code} · #{it.file.blob&.filename} · #{it.file.blob&.key}" }
      exit 1
    end
  end
end
