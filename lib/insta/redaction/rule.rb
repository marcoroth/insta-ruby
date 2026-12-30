# frozen_string_literal: true

require "pathname"

module Insta
  module Redaction
    class Rule
      attr_reader :redactions #: Hash[String | Regexp, untyped]

      #: (Hash[String | Regexp, untyped], ?files: (String | Array[String])?) -> void
      def initialize(redactions, files: nil)
        @redactions = redactions
        globs = files.is_a?(Array) ? files : [files].compact

        @globs = globs.map { |glob| Pathname.new(glob).cleanpath.to_s } #: Array[String]
        @root = File.join(Dir.pwd, "") #: String
      end

      #: () -> bool
      def limited?
        @globs.any?
      end

      #: (Array[String]) -> bool
      def applies_to?(paths)
        return true unless limited?

        paths.any? { |path| @globs.any? { |glob| match?(glob, path) } }
      end

      private

      #: (String, String) -> bool
      def match?(glob, path)
        File.fnmatch?(glob, path.delete_prefix(@root), File::FNM_PATHNAME | File::FNM_EXTGLOB)
      end
    end
  end
end
