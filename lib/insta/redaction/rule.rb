# frozen_string_literal: true

require "pathname"

module Insta
  module Redaction
    class Rule
      attr_reader :redactions #: Hash[String | Regexp | CSS, untyped]

      #: (Hash[String | Regexp | CSS, untyped], ?files: (String | Array[String])?, ?serializer: (Symbol | Array[Symbol])?) -> void
      def initialize(redactions, files: nil, serializer: nil)
        globs = files.is_a?(Array) ? files : [files].compact
        serializers = serializer.is_a?(Array) ? serializer : [serializer].compact

        @redactions = redactions
        @globs = globs.map { |glob| Pathname.new(glob).cleanpath.to_s } #: Array[String]
        @serializers = serializers #: Array[Symbol]
        @root = File.join(Dir.pwd, "") #: String
      end

      #: () -> bool
      def limited?
        limited_to_files? || @serializers.any?
      end

      #: () -> bool
      def limited_to_files?
        @globs.any?
      end

      #: (serializer: Symbol, paths: Array[String]) -> bool
      def applies_to?(serializer:, paths:)
        return false if @serializers.any? && !@serializers.include?(serializer)
        return true unless limited_to_files?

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
