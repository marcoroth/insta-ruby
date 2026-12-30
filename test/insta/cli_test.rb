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

  def in_project_with_inline_entry
    Dir.mktmpdir do |dir|
      project = File.join(dir, "project")
      outside = File.join(dir, "project-other", "other_test.rb")
      inside = File.join(project, "test", "some_test.rb")
      source = "assert_inline_snapshot(value)\n"

      [outside, inside].each do |file|
        FileUtils.mkdir_p(File.dirname(file))
        File.write(file, source)
      end

      Dir.chdir(project) { yield(inside, outside, source) }
    end
  end

  def write_inline_manifest(*files)
    FileUtils.mkdir_p("test/snapshots")
    entries = files.map { |file| { file: file, line: 1, content: "changed", old_content: "", type: "insert" } }

    File.write("test/snapshots/.insta-pending-inline", JSON.generate(entries))
  end

  test "accept only edits files inside of the project" do
    in_project_with_inline_entry do |inside, outside, source|
      write_inline_manifest(inside, outside)

      output = capture_stdout { Insta::CLI.new(["accept"]).run }

      assert_includes File.read(inside), "changed"
      assert_equal source, File.read(outside)
      assert_includes output, "Refused"
      assert_includes output, "other_test.rb:1"
      assert_equal([outside], Insta::Inline::PendingStore.load.map { |entry| entry[:file] })
    end
  end

  test "accept refuses relative paths that leave the project" do
    in_project_with_inline_entry do |_inside, outside, source|
      write_inline_manifest("../project-other/other_test.rb")

      output = capture_stdout { Insta::CLI.new(["accept"]).run }

      assert_equal source, File.read(outside)
      refute_includes output, "Accepted"
    end
  end

  test "accept refuses symlinks that leave the project" do
    in_project_with_inline_entry do |_inside, outside, source|
      File.symlink(File.dirname(outside), "test/linked")
      write_inline_manifest("test/linked/other_test.rb")

      capture_stdout { Insta::CLI.new(["accept"]).run }

      assert_equal source, File.read(outside)
    end
  end

  test "review refuses to accept files outside of the project" do
    in_project_with_inline_entry do |_inside, outside, source|
      write_inline_manifest(outside)
      stdin = $stdin
      $stdin = StringIO.new("a\n")

      output = capture_stdout { Insta::CLI.new(["review"]).run }

      assert_equal source, File.read(outside)
      assert_includes output, "Refused"
    ensure
      $stdin = stdin
    end
  end
end
