#!/usr/bin/env ruby
# frozen_string_literal: true

require "fileutils"
require "rbconfig"

root = File.expand_path("..", __dir__)
manifest = File.join(root, "ext", "rust_core", "Cargo.toml")
target_dir = File.join(root, "tmp", "rr002_test_hooks", "target")
output_dir = File.join(root, "tmp", "rr002_test_hooks")
built_so = File.join(target_dir, "release", "librust_core.so")
dest_so = File.join(output_dir, "rust_core.so")

FileUtils.mkdir_p(output_dir)

env = { "RUBY" => RbConfig.ruby }
cmd = [
  "cargo",
  "rustc",
  "--manifest-path",
  manifest,
  "--locked",
  "--release",
  "--features",
  "rr002-test-hooks",
  "--target-dir",
  target_dir,
  "--",
  "-C",
  "linker=gcc",
  "-C",
  "link-arg=-lm",
  "-l",
  "pthread"
]

abort("Failed to build rr002-test-hooks extension") unless system(env, *cmd)
abort("Built shared library not found: #{built_so}") unless File.exist?(built_so)

FileUtils.cp(built_so, dest_so)
File.chmod(0o755, dest_so)
puts "Built isolated rr002-test-hooks extension at #{dest_so} (#{File.size(dest_so)} bytes)"
