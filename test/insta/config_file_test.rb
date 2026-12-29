# frozen_string_literal: true

require_relative "../test_helper"
require "tmpdir"
require "fileutils"
require "open3"
require "rbconfig"

class ConfigFileTest < Minitest::Spec
  LIB = File.expand_path("../../lib", __dir__)
  EXE = File.expand_path("../../exe/insta", __dir__)

  def write_config(dir, snapshot_path)
    File.write(File.join(dir, ".insta.rb"), <<~RUBY)
      require "insta"
      Insta.configure { |config| config.snapshot_path = #{snapshot_path.inspect} }
    RUBY
  end

  def ruby_eval(dir, code)
    stdout, stderr, status = Open3.capture3(
      RbConfig.ruby, "-I", LIB, "-e", code,
      chdir: dir
    )
    [stdout, stderr, status]
  end

  test "requiring insta loads .insta.rb from the current directory" do
    Dir.mktmpdir do |dir|
      write_config(dir, "spec/snapshots")

      stdout, stderr, status = ruby_eval(dir, 'require "insta"; puts Insta.configuration.snapshot_path')

      assert status.success?, stderr
      assert_equal "spec/snapshots", stdout.strip
    end
  end

  test "requiring insta loads .insta.rb from a parent directory" do
    Dir.mktmpdir do |dir|
      write_config(dir, "spec/snapshots")
      nested = File.join(dir, "spec", "models")
      FileUtils.mkdir_p(nested)

      stdout, stderr, status = ruby_eval(nested, 'require "insta"; puts Insta.configuration.snapshot_path')

      assert status.success?, stderr
      assert_equal "spec/snapshots", stdout.strip
    end
  end

  test "the CLI loads .insta.rb before reporting status" do
    Dir.mktmpdir do |dir|
      write_config(dir, "spec/snapshots")

      stdout, stderr, status = Open3.capture3(RbConfig.ruby, "-I", LIB, EXE, "status", chdir: dir)

      assert status.success?, stderr
      assert_includes stdout, "spec/snapshots"
      refute_includes stdout, "test/snapshots"
    end
  end

  test "does not change defaults when no .insta.rb exists" do
    Dir.mktmpdir do |dir|
      stdout, stderr, status = ruby_eval(dir, 'require "insta"; puts Insta.configuration.snapshot_path')

      assert status.success?, stderr
      assert_equal "test/snapshots", stdout.strip
    end
  end
end
