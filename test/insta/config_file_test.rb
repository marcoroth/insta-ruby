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

  def snapshot_path_after(dir, code)
    stdout, stderr, status = ruby_eval(dir, "#{code}; puts Insta.configuration.snapshot_path")

    assert status.success?, stderr
    stdout.strip
  end

  def run_cli(dir, *)
    Open3.capture3(RbConfig.ruby, "-I", LIB, EXE, *, chdir: dir)
  end

  {
    "insta/minitest" => 'require "insta/minitest"',
    "insta/rspec" => 'require "rspec/core"; require "insta/rspec"',
    "the Minitest plugin" => 'require "minitest"; require "minitest/insta_plugin"; Minitest.plugin_insta_init({})',
  }.each do |name, code|
    test "#{name} loads .insta.rb from the current directory" do
      Dir.mktmpdir do |dir|
        write_config(dir, "spec/snapshots")

        assert_equal "spec/snapshots", snapshot_path_after(dir, code)
      end
    end

    test "#{name} ignores .insta.rb in a parent directory" do
      Dir.mktmpdir do |dir|
        write_config(dir, "spec/snapshots")
        nested = File.join(dir, "spec", "models")
        FileUtils.mkdir_p(nested)

        assert_equal "test/snapshots", snapshot_path_after(nested, code)
      end
    end
  end

  test "requiring insta on its own does not execute .insta.rb" do
    Dir.mktmpdir do |dir|
      write_config(dir, "spec/snapshots")

      assert_equal "test/snapshots", snapshot_path_after(dir, 'require "insta"')
    end
  end

  test "the test helper can override .insta.rb" do
    Dir.mktmpdir do |dir|
      write_config(dir, "spec/snapshots")
      code = 'require "insta/minitest"; Insta.configure { |config| config.snapshot_path = "other/snapshots" }'

      assert_equal "other/snapshots", snapshot_path_after(dir, code)
    end
  end

  test "the CLI loads .insta.rb before reporting status" do
    Dir.mktmpdir do |dir|
      write_config(dir, "spec/snapshots")

      stdout, stderr, status = run_cli(dir, "status")

      assert status.success?, stderr
      assert_includes stdout, "spec/snapshots"
      refute_includes stdout, "test/snapshots"
    end
  end

  test "the CLI does not execute .insta.rb for help and version" do
    Dir.mktmpdir do |dir|
      File.write(File.join(dir, ".insta.rb"), 'abort "executed .insta.rb"')

      [[], ["help"], ["--help"], ["-h"], ["--version"], ["-v"]].each do |args|
        _stdout, stderr, status = run_cli(dir, *args)

        assert status.success?, "insta #{args.join(" ")}: #{stderr}"
      end
    end
  end

  test "does not change defaults when no .insta.rb exists" do
    Dir.mktmpdir do |dir|
      stdout, stderr, status = ruby_eval(dir, 'require "insta/minitest"; puts Insta.configuration.snapshot_path')

      assert status.success?, stderr
      assert_equal "test/snapshots", stdout.strip
    end
  end
end
