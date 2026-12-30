# frozen_string_literal: true

require_relative "../test_helper"
require "insta/cli"
require "tmpdir"
require "fileutils"
require "stringio"

class CLITest < Minitest::Spec
  def capture_stdout
    original = $stdout
    captured = StringIO.new
    $stdout = captured
    yield
    captured.string
  ensure
    $stdout = original
  end

  test "pending lists snapshots stored under dot-prefixed directories" do
    Dir.mktmpdir do |dir|
      snapshot_path = File.join(dir, "snapshots")
      hidden = File.join(snapshot_path, ".hello")
      visible = File.join(snapshot_path, "hello")
      FileUtils.mkdir_p(hidden)
      FileUtils.mkdir_p(visible)
      File.write(File.join(hidden, "matches_its_snapshot.snap.new"), "hidden")
      File.write(File.join(visible, "matches_its_snapshot.snap.new"), "visible")

      Insta.configure { |config| config.snapshot_path = snapshot_path }

      output = capture_stdout { Insta::CLI.new(["pending"]).run }

      assert_includes output, File.join(hidden, "matches_its_snapshot.snap.new")
      assert_includes output, File.join(visible, "matches_its_snapshot.snap.new")
      assert_includes output, "Pending snapshots"
    end
  end

  test "accept applies pending snapshots stored under dot-prefixed directories" do
    Dir.mktmpdir do |dir|
      snapshot_path = File.join(dir, "snapshots")
      hidden = File.join(snapshot_path, ".hello")
      FileUtils.mkdir_p(hidden)
      pending = File.join(hidden, "matches_its_snapshot.snap.new")
      accepted = File.join(hidden, "matches_its_snapshot.snap")
      File.write(pending, "hidden")

      Insta.configure { |config| config.snapshot_path = snapshot_path }

      capture_stdout { Insta::CLI.new(["accept"]).run }

      assert_path_exists accepted
      refute_path_exists pending
      assert_equal "hidden", File.read(accepted)
    end
  end
end
