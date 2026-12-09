# Add your own tasks in files placed in lib/tasks ending in .rake,
# for example lib/tasks/capistrano.rake, and they will automatically be available to Rake.

require_relative "config/application"

Rails.application.load_tasks

require "rake/extensiontask"

Rake::ExtensionTask.new("rust_core") do |ext|
  ext.lib_dir = "lib/rust_core"
end
