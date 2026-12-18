namespace :demo do
  desc "Replace this checkout's database with the bakery demo, \"Forno & Farinha\" (idempotent; never the owner's data)"
  task reset: :environment do
    DemoContent.reset
    Harness.machine.seed_demo
    DemoContent.counts.each { |table, count| puts format("%-32s %6d", table, count) if count.positive? }
  end

  desc "The bakery demo plus N generated tasks and what surrounds them, for volume (generated, never committed)"
  task :scale, [ :count ] => :environment do |_task, args|
    DemoContent.scale(args.fetch(:count, 1000))
    DemoContent.counts.each { |table, count| puts format("%-32s %6d", table, count) if count.positive? }
  end
end
